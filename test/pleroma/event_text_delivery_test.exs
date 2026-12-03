# Unfathomably BE: event_text_delivery_test.exs
# Exercises real local protocol records and mail rendering for Event metadata.
# Owns rollback-only SQL fixtures; no remote delivery, relays or real email.

defmodule Pleroma.EventTextDeliveryTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Diaspora
  alias Pleroma.Emails.UserEmail
  alias Pleroma.Keys
  alias Pleroma.Nostr
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI

  @metadata %{
    "type" => "Event",
    "name" => "Community meeting",
    "startTime" => "2026-10-15T18:00:00Z",
    "location" => %{"name" => "Community hall"},
    "url" => "https://events.example/meeting"
  }

  setup do
    clear_config([Nostr, :enabled], false)
    :ok
  end

  test "native Nostr calendar records retain metadata tags without a duplicated text summary" do
    enable_nostr()
    activity = event_activity(insert(:user))
    Nostr.Bridge.publish_activity(activity)
    assert %{data: event} = Nostr.Store.get_by_ap_activity_id(activity.id)
    assert event["kind"] == 31_923
    assert event["content"] == "Meetup description"
    assert ["title", "Community meeting"] in event["tags"]
    assert Enum.any?(event["tags"], &match?(["start", _value], &1))
  end

  test "an event without a usable native calendar date still has meaningful Nostr text" do
    enable_nostr()
    activity = event_activity(insert(:user), %{"startTime" => "not-a-date"})
    Nostr.Bridge.publish_activity(activity)
    assert %{data: event} = Nostr.Store.get_by_ap_activity_id(activity.id)
    assert event["kind"] == 1
    assert event["content"] =~ "Community meeting"
    assert event["content"] =~ "Starts: not-a-date"
    assert event["content"] =~ "Community hall"
  end

  test "diaspora records and signed-delivery jobs contain readable event details" do
    sender = insert(:user)
    diaspora_follower(sender)
    activity = event_activity(sender)
    assert :ok = Diaspora.Publisher.publish(activity)

    assert %{data: data, raw_xml: xml} =
             Diaspora.Store.get_by_ap_object_id(activity.object.data["id"])

    assert data["text"] =~ "Community meeting"
    assert data["text"] =~ "Community hall"
    assert {:ok, decoded} = Diaspora.Protocol.parse_entity(xml)
    assert decoded["text"] == data["text"]
    assert_enqueued(worker: Pleroma.Workers.DiasporaDeliveryWorker)
  end

  test "a stale public Create cannot export event details after its object becomes private to diaspora" do
    sender = insert(:user)
    diaspora_follower(sender)
    activity = event_activity(sender, %{"to" => [sender.ap_id], "cc" => []})
    assert :ok = Diaspora.Publisher.publish(activity)
    assert Diaspora.Store.get_by_ap_object_id(activity.object.data["id"]) == nil
    refute_enqueued(worker: Pleroma.Workers.DiasporaDeliveryWorker)
  end

  test "a stale public Create cannot export private event details to Nostr" do
    enable_nostr()
    sender = insert(:user)
    activity = event_activity(sender, %{"to" => [sender.ap_id], "cc" => []})
    Nostr.Bridge.publish_activity(activity)
    assert Nostr.Store.get_by_ap_activity_id(activity.id) == nil
  end

  test "diaspora does not export local-only or direct objects carrying a public envelope" do
    sender = insert(:user)
    diaspora_follower(sender)

    for patch <- [%{"localOnly" => true}, %{"directMessage" => true}] do
      activity = event_activity(sender, patch)
      assert :ok = Diaspora.Publisher.publish(activity)
      assert Diaspora.Store.get_by_ap_object_id(activity.object.data["id"]) == nil
    end

    refute_enqueued(worker: Pleroma.Workers.DiasporaDeliveryWorker)
  end

  test "a digest remains meaningful when an event has no description" do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    sender = insert(:user)
    date = Timex.now() |> Timex.shift(days: -10) |> Timex.to_naive_datetime()
    recipient = insert(:user, last_digest_emailed_at: date)
    event_activity(sender, %{"content" => nil}, "@#{recipient.nickname} Meetup description")
    Pleroma.Tests.ObanHelpers.perform_all()
    assert %Swoosh.Email{} = email = UserEmail.digest_email(recipient)
    assert email.html_body =~ "Community meeting"
    assert email.html_body =~ "Community hall"
    assert email.html_body =~ "2026-10-15T18:00:00Z"
  end

  test "digest email sanitizes hostile stored content before rendering" do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    sender = insert(:user)
    date = Timex.now() |> Timex.shift(days: -10) |> Timex.to_naive_datetime()
    recipient = insert(:user, last_digest_emailed_at: date)

    event_activity(
      sender,
      %{"content" => "<p>Safe text</p><img src=x onerror=alert(1)><script>alert(1)</script>"},
      "@#{recipient.nickname} Meetup description"
    )

    Pleroma.Tests.ObanHelpers.perform_all()
    assert %Swoosh.Email{} = email = UserEmail.digest_email(recipient)
    assert email.html_body =~ "Safe text"
    refute email.html_body =~ "<script"
    refute email.html_body =~ "onerror="
  end

  test "the new-user digest template includes typed event details" do
    sender = insert(:user)
    activity = event_activity(sender)

    html =
      Phoenix.View.render_to_string(Pleroma.Web.EmailView, "new_users_digest.html", %{
        users_and_statuses: [{sender, 1, activity}],
        styling: Pleroma.Config.get([UserEmail, :styling])
      })

    assert html =~ "Community meeting"
    assert html =~ "Community hall"
  end

  defp event_activity(sender, patch \\ %{}, text \\ "Meetup description") do
    {:ok, activity} = CommonAPI.post(sender, %{status: text})
    original = Object.normalize(activity, fetch: false)
    data = original.data |> Map.merge(@metadata) |> Map.merge(patch)
    object = original |> Ecto.Changeset.change(data: data) |> Repo.update!()
    Object.set_cache(object)
    %{activity | object: object}
  end

  defp diaspora_follower(sender) do
    remote = insert(:user, local: false)
    {:ok, _private, public} = Keys.keys_from_pem(sender.keys)
    public = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPublicKey, public)])

    %Diaspora.Entity{}
    |> Diaspora.Entity.changeset(%{
      user_id: remote.id,
      diaspora_id: "reader@pod.example",
      guid: Ecto.UUID.generate(),
      pod_url: "https://pod.example",
      public_key: public
    })
    |> Repo.insert!()

    {:ok, _remote, _sender} = User.follow(remote, sender, :follow_accept)
    remote
  end

  defp enable_nostr do
    clear_config([Nostr],
      enabled: true,
      bridge_secret: String.duplicate("bridge-secret-", 3),
      relay_url: "wss://local.example/relay",
      external_relays: [],
      discovery_relays: [],
      allow_user_relays: true
    )
  end
end

# end of event_text_delivery_test.exs
