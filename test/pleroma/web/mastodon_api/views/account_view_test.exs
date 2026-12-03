# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.AccountViewTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.FederationStatus
  alias Pleroma.FollowingRelationship
  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.AccountView

  import Pleroma.Factory
  import Tesla.Mock

  setup do
    mock(fn env -> HttpRequestMock.request(env) end)
    :ok
  end

  test "Represent a user account" do
    background_image = %{
      "url" => [%{"href" => "https://example.com/images/asuka_hospital.png"}]
    }

    user =
      insert(:user, %{
        follower_count: 0,
        note_count: 5,
        background: background_image,
        nickname: "shp@shitposter.club",
        name: ":karjalanpiirakka: shp",
        bio:
          "<script src=\"invalid-html\"></script><span>valid html</span>. a<br>b<br/>c<br >d<br />f '&<>\"",
        inserted_at: ~N[2017-08-15 15:47:06.597036],
        emoji: %{"karjalanpiirakka" => "/file.png"},
        raw_bio: "valid html. a\nb\nc\nd\nf '&<>\"",
        also_known_as: ["https://shitposter.zone/users/shp"]
      })

    federation = FederationStatus.for_user(user)

    expected = %{
      id: to_string(user.id),
      local: true,
      username: "shp",
      acct: user.nickname,
      display_name: user.name,
      locked: false,
      created_at: "2017-08-15T15:47:06.000Z",
      followers_count: 0,
      following_count: 0,
      statuses_count: 5,
      note: "<span>valid html</span>. a<br/>b<br/>c<br/>d<br/>f &#39;&amp;&lt;&gt;&quot;",
      url: user.ap_id,
      avatar: "http://localhost:4001/images/avi.png",
      avatar_description: "",
      avatar_static: "http://localhost:4001/images/avi.png",
      header: "http://localhost:4001/images/banner.png",
      header_description: "",
      header_static: "http://localhost:4001/images/banner.png",
      emojis: [
        %{
          static_url: "/file.png",
          url: "/file.png",
          shortcode: "karjalanpiirakka",
          visible_in_picker: false
        }
      ],
      fields: [],
      bot: false,
      source: %{
        note: "valid html. a\nb\nc\nd\nf '&<>\"",
        sensitive: false,
        pleroma: %{
          actor_type: "Person",
          actor_types: [],
          discoverable: true,
          indexable: nil
        },
        fields: []
      },
      fqn: "shp@shitposter.club",
      last_status_at: nil,
      pleroma: %{
        ap_id: user.ap_id,
        actor_types: [],
        also_known_as: ["https://shitposter.zone/users/shp"],
        avatar_description: "",
        background_image: "https://example.com/images/asuka_hospital.png",
        favicon: nil,
        header_description: "",
        identity_proofs: [],
        is_confirmed: true,
        is_local: true,
        tags: [],
        is_admin: false,
        is_moderator: false,
        is_suggested: false,
        hide_favorites: true,
        hide_followers: false,
        hide_follows: false,
        hide_followers_count: false,
        hide_follows_count: false,
        federation: federation,
        relationship: %{},
        skip_thread_containment: false,
        accepts_chat_messages: nil,
        reposter: false,
        location: nil
      }
    }

    assert expected == AccountView.render("show.json", %{user: user, skip_visibility_check: true})
  end

  describe "roles and privileges" do
    setup do
      clear_config([:instance, :moderator_privileges], [:cofe, :only_moderator])
      clear_config([:instance, :admin_privileges], [:cofe, :only_admin])

      %{
        user: insert(:user),
        moderator: insert(:user, is_moderator: true),
        admin: insert(:user, is_admin: true),
        moderator_admin: insert(:user, is_moderator: true, is_admin: true),
        user_no_show_roles: insert(:user, show_role: false),
        moderator_admin_no_show_roles:
          insert(:user, is_moderator: true, is_admin: true, show_role: false)
      }
    end

    test "shows roles when show_role: true", %{
      user: user,
      moderator: moderator,
      admin: admin,
      moderator_admin: moderator_admin,
      user_no_show_roles: user_no_show_roles,
      moderator_admin_no_show_roles: moderator_admin_no_show_roles
    } do
      assert %{pleroma: %{is_moderator: false, is_admin: false}} =
               AccountView.render("show.json", %{user: user, skip_visibility_check: true})

      assert %{pleroma: %{is_moderator: true, is_admin: false}} =
               AccountView.render("show.json", %{user: moderator, skip_visibility_check: true})

      assert %{pleroma: %{is_moderator: false, is_admin: true}} =
               AccountView.render("show.json", %{user: admin, skip_visibility_check: true})

      assert %{pleroma: %{is_moderator: true, is_admin: true}} =
               AccountView.render("show.json", %{
                 user: moderator_admin,
                 skip_visibility_check: true
               })

      refute match?(
               %{pleroma: %{is_moderator: _}},
               AccountView.render("show.json", %{
                 user: user_no_show_roles,
                 skip_visibility_check: true
               })
             )

      refute match?(
               %{pleroma: %{is_admin: _}},
               AccountView.render("show.json", %{
                 user: user_no_show_roles,
                 skip_visibility_check: true
               })
             )

      refute match?(
               %{pleroma: %{is_moderator: _}},
               AccountView.render("show.json", %{
                 user: moderator_admin_no_show_roles,
                 skip_visibility_check: true
               })
             )

      refute match?(
               %{pleroma: %{is_admin: _}},
               AccountView.render("show.json", %{
                 user: moderator_admin_no_show_roles,
                 skip_visibility_check: true
               })
             )

      refute match?(
               %{pleroma: %{privileges: _}},
               AccountView.render("show.json", %{user: user, skip_visibility_check: true})
             )
    end

    test "shows roles and privileges when viewing own account, even when show_role: false", %{
      user_no_show_roles: user_no_show_roles,
      moderator_admin_no_show_roles: moderator_admin_no_show_roles
    } do
      assert %{pleroma: %{is_moderator: false, is_admin: false, privileges: []}} =
               AccountView.render("show.json", %{
                 user: user_no_show_roles,
                 skip_visibility_check: true,
                 for: user_no_show_roles
               })

      assert %{
               pleroma: %{
                 is_moderator: true,
                 is_admin: true,
                 privileges: privileges
               }
             } =
               AccountView.render("show.json", %{
                 user: moderator_admin_no_show_roles,
                 skip_visibility_check: true,
                 for: moderator_admin_no_show_roles
               })

      assert [:cofe, :only_admin, :only_moderator] == privileges |> Enum.sort()
    end
  end

  describe "favicon" do
    setup do
      [
        user:
          insert(:user,
            local: false,
            nickname: "shp@shitposter.club",
            ap_id: "https://shitposter.club/users/shp"
          )
      ]
    end

    test "is parsed when :instance_favicons is enabled", %{user: user} do
      clear_config([:instances_favicons, :enabled], true)

      Repo.insert!(%Instance{
        host: "shitposter.club",
        favicon:
          "https://shitposter.club/plugins/Qvitter/img/gnusocial-favicons/favicon-16x16.png",
        favicon_updated_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      })

      assert %{
               pleroma: %{
                 favicon:
                   "https://shitposter.club/plugins/Qvitter/img/gnusocial-favicons/favicon-16x16.png"
               }
             } = AccountView.render("show.json", %{user: user, skip_visibility_check: true})
    end

    test "is nil when :instances_favicons is disabled", %{user: user} do
      assert %{pleroma: %{favicon: nil}} =
               AccountView.render("show.json", %{user: user, skip_visibility_check: true})
    end

    test "repairs and proxies malformed remote favicon URLs" do
      clear_config([:instances_favicons, :enabled], true)
      clear_config([:media_proxy, :enabled], true)

      user =
        insert(:user,
          local: false,
          nickname: "reader@sakurajima.social",
          ap_id: "https://sakurajima.social/users/reader"
        )

      Repo.insert!(%Instance{
        host: "sakurajima.social",
        favicon: "https:///media.sakurajima.social/sakura-new.png",
        favicon_updated_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      })

      assert %{pleroma: %{favicon: favicon}} =
               AccountView.render("show.json", %{user: user, skip_visibility_check: true})

      assert String.starts_with?(favicon, Pleroma.Web.Endpoint.url() <> "/proxy/")
      refute String.contains?(favicon, "https:///media.sakurajima.social")
    end
  end

  test "Represent the user account for the account owner" do
    user = insert(:user)

    notification_settings = %{
      block_from_strangers: false,
      hide_notification_contents: false
    }

    privacy = user.default_scope

    assert %{
             pleroma: %{notification_settings: ^notification_settings, allow_following_move: true},
             source: %{privacy: ^privacy}
           } = AccountView.render("show.json", %{user: user, for: user})
  end

  test "Represent a Service(bot) account" do
    user =
      insert(:user, %{
        follower_count: 0,
        note_count: 5,
        actor_type: "Service",
        nickname: "shp@shitposter.club",
        inserted_at: ~N[2017-08-15 15:47:06.597036]
      })

    federation = FederationStatus.for_user(user)

    expected = %{
      id: to_string(user.id),
      local: true,
      username: "shp",
      acct: user.nickname,
      display_name: user.name,
      locked: false,
      created_at: "2017-08-15T15:47:06.000Z",
      followers_count: 0,
      following_count: 0,
      statuses_count: 5,
      note: user.bio,
      url: user.ap_id,
      avatar: "http://localhost:4001/images/avi.png",
      avatar_description: "",
      avatar_static: "http://localhost:4001/images/avi.png",
      header: "http://localhost:4001/images/banner.png",
      header_description: "",
      header_static: "http://localhost:4001/images/banner.png",
      emojis: [],
      fields: [],
      bot: true,
      source: %{
        note: user.bio,
        sensitive: false,
        pleroma: %{
          actor_type: "Service",
          actor_types: [],
          discoverable: true,
          indexable: nil
        },
        fields: []
      },
      fqn: "shp@shitposter.club",
      last_status_at: nil,
      pleroma: %{
        ap_id: user.ap_id,
        actor_types: [],
        also_known_as: [],
        avatar_description: "",
        background_image: nil,
        favicon: nil,
        header_description: "",
        identity_proofs: [],
        is_confirmed: true,
        is_local: true,
        tags: [],
        is_admin: false,
        is_moderator: false,
        is_suggested: false,
        hide_favorites: true,
        hide_followers: false,
        hide_follows: false,
        hide_followers_count: false,
        hide_follows_count: false,
        federation: federation,
        relationship: %{},
        skip_thread_containment: false,
        accepts_chat_messages: nil,
        reposter: false,
        location: nil
      }
    }

    assert expected == AccountView.render("show.json", %{user: user, skip_visibility_check: true})
  end

  test "Represent a Funkwhale channel" do
    clear_config([:instance, :federating], true)

    {:ok, user} =
      User.get_or_fetch_by_ap_id(
        "https://channels.tests.funkwhale.audio/federation/actors/compositions"
      )

    assert represented =
             AccountView.render("show.json", %{user: user, skip_visibility_check: true})

    assert represented.acct == "compositions@channels.tests.funkwhale.audio"
    assert represented.url == "https://channels.tests.funkwhale.audio/channels/compositions"
  end

  test "Represent every advertised type of a multi-type ForgeFed actor" do
    user =
      insert(:user,
        local: false,
        actor_type: "Repository",
        actor_types: ["Repository", "TicketTracker", "PatchTracker"]
      )

    represented =
      AccountView.render("show.json", %{user: user, skip_visibility_check: true})

    assert represented.source.pleroma.actor_type == "Repository"

    assert represented.source.pleroma.actor_types == [
             "Repository",
             "TicketTracker",
             "PatchTracker"
           ]

    assert represented.pleroma.actor_types == ["Repository", "TicketTracker", "PatchTracker"]
  end

  test "Represent verified linked identities as public profile metadata" do
    identity_proofs = [
      %{
        "type" => "VerifiableIdentityStatement",
        "subject" => "did:key:z6Mkexample",
        "alsoKnownAs" => "https://remote.example/users/alice",
        "proof" => %{
          "type" => "DataIntegrityProof",
          "cryptosuite" => "eddsa-jcs-2022",
          "created" => "2026-08-10T12:00:00Z",
          "verificationMethod" => "did:key:z6Mkexample",
          "proofPurpose" => "assertionMethod",
          "proofValue" => "zexample"
        }
      }
    ]

    user =
      insert(:user,
        local: false,
        ap_id: "https://remote.example/users/alice",
        identity_proofs: identity_proofs
      )

    assert %{pleroma: %{identity_proofs: ^identity_proofs}} =
             AccountView.render("show.json", %{user: user, for: nil})
  end

  test "Represent a Manyfold model actor with native presentation metadata" do
    user =
      insert(:user,
        local: false,
        actor_type: "Service",
        actor_types: ["Service"],
        actor_extensions: %{
          "f3di:concreteType" => "3DModel",
          "spdx:license" => %{"spdx:licenseId" => "MIT"},
          "context" => [
            %{"@id" => "https://manyfold.example/collections/calibration"}
          ]
        }
      )

    represented =
      AccountView.render("show.json", %{user: user, skip_visibility_check: true})

    assert represented.pleroma.native.type == "3DModel"
    assert represented.pleroma.native.class == "resource"
    assert represented.pleroma.native.controls == ["open"]
    assert represented.pleroma.native.fields.license == "MIT"

    assert represented.pleroma.native.fields.collections == [
             "https://manyfold.example/collections/calibration"
           ]
  end

  test "Represent a deactivated user for a privileged user" do
    clear_config([:instance, :moderator_privileges], [:users_manage_activation_state])

    admin = insert(:user, is_moderator: true)
    deactivated_user = insert(:user, is_active: false)
    represented = AccountView.render("show.json", %{user: deactivated_user, for: admin})
    assert represented[:pleroma][:deactivated] == true
  end

  test "Represent a smaller mention" do
    user = insert(:user)

    expected = %{
      id: to_string(user.id),
      acct: user.nickname,
      username: user.nickname,
      url: user.ap_id,
      actor_type: user.actor_type
    }

    assert expected == AccountView.render("mention.json", %{user: user})
  end

  test "uses the native AT Protocol handle as a mention label" do
    user = insert(:user)

    %Pleroma.ATProto.Identity{}
    |> Pleroma.ATProto.Identity.changeset(%{
      user_id: user.id,
      did: "did:plc:mentionlabel",
      handle: "alice.bsky.social"
    })
    |> Pleroma.Repo.insert!()

    mention = AccountView.render("mention.json", %{user: user})

    assert mention.acct == user.nickname
    assert mention.username == "alice.bsky.social"
  end

  test "uses the portable Nostr identity as a mention label" do
    user = insert(:user)

    %Pleroma.Nostr.Entity{}
    |> Pleroma.Nostr.Entity.changeset(%{
      user_id: user.id,
      kind: "mirror_profile",
      pubkey: String.duplicate("c", 64),
      relay_url: "wss://nostr.example"
    })
    |> Pleroma.Repo.insert!()

    mention = AccountView.render("mention.json", %{user: user})

    assert mention.acct == user.nickname
    assert String.starts_with?(mention.username, "npub1")
  end

  test "demands :for or :skip_visibility_check option for account rendering" do
    clear_config([:restrict_unauthenticated, :profiles, :local], false)

    user = insert(:user)
    user_id = user.id

    assert %{id: ^user_id} = AccountView.render("show.json", %{user: user, for: nil})
    assert %{id: ^user_id} = AccountView.render("show.json", %{user: user, for: user})

    assert %{id: ^user_id} =
             AccountView.render("show.json", %{user: user, skip_visibility_check: true})

    assert_raise RuntimeError, ~r/:skip_visibility_check or :for option is required/, fn ->
      AccountView.render("show.json", %{user: user})
    end
  end

  describe "relationship" do
    defp test_relationship_rendering(user, other_user, expected_result) do
      expected_result =
        expected_result
        |> Map.put_new(:federation, FederationStatus.for_user(other_user))
        |> Map.put_new(:federation_blocked, false)

      opts = %{user: user, target: other_user, relationships: nil}
      assert expected_result == AccountView.render("relationship.json", opts)

      relationships_opt = UserRelationship.view_relationships_option(user, [other_user])
      opts = Map.put(opts, :relationships, relationships_opt)
      assert expected_result == AccountView.render("relationship.json", opts)

      assert [expected_result] ==
               AccountView.render("relationships.json", %{user: user, targets: [other_user]})
    end

    @blank_response %{
      following: false,
      followed_by: false,
      blocking: false,
      blocked_by: false,
      muting: false,
      muting_notifications: false,
      subscribing: false,
      notifying: false,
      requested: false,
      requested_by: false,
      domain_blocking: false,
      showing_reblogs: true,
      endorsed: false,
      note: "",
      block_expires_at: nil,
      mute_expires_at: nil
    }

    test "represent a relationship for the following and followed user" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, user, other_user} = User.follow(user, other_user)
      {:ok, other_user, user} = User.follow(other_user, user)
      {:ok, _subscription} = User.subscribe(user, other_user)
      {:ok, _user_relationships} = User.mute(user, other_user, %{notifications: true})
      {:ok, _reblog_mute} = CommonAPI.hide_reblogs(user, other_user)

      expected =
        Map.merge(
          @blank_response,
          %{
            following: true,
            followed_by: true,
            muting: true,
            muting_notifications: true,
            subscribing: true,
            notifying: true,
            showing_reblogs: false,
            id: to_string(other_user.id)
          }
        )

      test_relationship_rendering(user, other_user, expected)
    end

    test "represent a relationship for the blocking and blocked user" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, user, other_user} = User.follow(user, other_user)
      {:ok, _subscription} = User.subscribe(user, other_user)
      {:ok, _user_relationship} = User.block(user, other_user)
      {:ok, _user_relationship} = User.block(other_user, user)

      expected =
        Map.merge(
          @blank_response,
          %{following: false, blocking: true, blocked_by: true, id: to_string(other_user.id)}
        )

      test_relationship_rendering(user, other_user, expected)
    end

    test "represent a relationship for the user blocking a domain" do
      user = insert(:user)
      other_user = insert(:user, ap_id: "https://bad.site/users/other_user")

      {:ok, user} = User.block_domain(user, "bad.site")

      expected =
        Map.merge(
          @blank_response,
          %{domain_blocking: true, blocking: false, id: to_string(other_user.id)}
        )

      test_relationship_rendering(user, other_user, expected)
    end

    test "represent a relationship for the user with a pending follow request" do
      user = insert(:user)
      other_user = insert(:user, is_locked: true)

      {:ok, user, other_user, _} = CommonAPI.follow(user, other_user)
      user = User.get_cached_by_id(user.id)
      other_user = User.get_cached_by_id(other_user.id)

      expected =
        Map.merge(
          @blank_response,
          %{requested: true, following: false, id: to_string(other_user.id)}
        )

      test_relationship_rendering(user, other_user, expected)
    end

    test "represent a relationship when the other user requested to follow us" do
      user = insert(:user, is_locked: true)
      other_user = insert(:user)

      {:ok, other_user, user, _} = CommonAPI.follow(other_user, user)
      user = User.get_cached_by_id(user.id)
      other_user = User.get_cached_by_id(other_user.id)

      expected =
        Map.merge(
          @blank_response,
          %{requested_by: true, followed_by: false, id: to_string(other_user.id)}
        )

      test_relationship_rendering(user, other_user, expected)
    end

    test "represent local federation policy in the relationship" do
      clear_config([:mrf_simple, :reject], [{"blocked.example", "Federation paused"}])

      user = insert(:user)

      other_user =
        insert(:user,
          local: false,
          nickname: "alice@blocked.example",
          ap_id: "https://blocked.example/users/alice"
        )

      assert %{
               federation_blocked: true,
               federation: %{
                 defederated: true,
                 host: "blocked.example",
                 message: "Federation paused",
                 reason: "Federation paused",
                 severity: "reject"
               }
             } = AccountView.render("relationship.json", %{user: user, target: other_user})
    end
  end

  test "returns the settings store if the requesting user is the represented user and it's requested specifically" do
    user = insert(:user, pleroma_settings_store: %{fe: "test"})

    result =
      AccountView.render("show.json", %{user: user, for: user, with_pleroma_settings: true})

    assert result.pleroma.settings_store == %{:fe => "test"}

    result = AccountView.render("show.json", %{user: user, for: nil, with_pleroma_settings: true})
    assert result.pleroma[:settings_store] == nil

    result = AccountView.render("show.json", %{user: user, for: user})
    assert result.pleroma[:settings_store] == nil
  end

  test "doesn't sanitize display names" do
    user = insert(:user, name: "<marquee> username </marquee>")
    result = AccountView.render("show.json", %{user: user, skip_visibility_check: true})
    assert result.display_name == "<marquee> username </marquee>"
  end

  test "never display nil user follow counts" do
    user = insert(:user, following_count: 0, follower_count: 0)
    result = AccountView.render("show.json", %{user: user, skip_visibility_check: true})

    assert result.following_count == 0
    assert result.followers_count == 0
  end

  describe "hiding follows/following" do
    test "shows when follows/followers stats are hidden and sets follow/follower count to 0" do
      user =
        insert(:user, %{
          hide_followers: true,
          hide_followers_count: true,
          hide_follows: true,
          hide_follows_count: true
        })

      other_user = insert(:user)
      {:ok, user, other_user, _activity} = CommonAPI.follow(user, other_user)
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{
               followers_count: 0,
               following_count: 0,
               pleroma: %{hide_follows_count: true, hide_followers_count: true}
             } = AccountView.render("show.json", %{user: user, skip_visibility_check: true})
    end

    test "shows when follows/followers are hidden" do
      user = insert(:user, hide_followers: true, hide_follows: true)
      other_user = insert(:user)
      {:ok, user, other_user, _activity} = CommonAPI.follow(user, other_user)
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{
               followers_count: 1,
               following_count: 1,
               pleroma: %{hide_follows: true, hide_followers: true}
             } = AccountView.render("show.json", %{user: user, skip_visibility_check: true})
    end

    test "shows actual follower/following count to the account owner" do
      user = insert(:user, hide_followers: true, hide_follows: true)
      other_user = insert(:user)
      {:ok, user, other_user, _activity} = CommonAPI.follow(user, other_user)

      assert User.following?(user, other_user)
      assert Pleroma.FollowingRelationship.follower_count(other_user) == 1
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{
               followers_count: 1,
               following_count: 1
             } = AccountView.render("show.json", %{user: user, for: user})
    end

    test "does not count dormant remote follow edges for local accounts" do
      clear_config([:instance, :dormant_instance_timeout_days], 1)

      user = insert(:user)

      active_remote =
        insert(:user,
          local: false,
          nickname: "active@active.example",
          ap_id: "https://active.example/users/active",
          follower_address: "https://active.example/users/active/followers"
        )

      dormant_remote =
        insert(:user,
          local: false,
          nickname: "dormant@dormant.example",
          ap_id: "https://dormant.example/users/dormant",
          follower_address: "https://dormant.example/users/dormant/followers"
        )

      FollowingRelationship.follow(active_remote, user, :follow_accept)
      FollowingRelationship.follow(dormant_remote, user, :follow_accept)
      FollowingRelationship.follow(user, active_remote, :follow_accept)
      FollowingRelationship.follow(user, dormant_remote, :follow_accept)

      Instances.set_unreachable("dormant.example", Instances.dormant_datetime_threshold())

      assert %{
               followers_count: 1,
               following_count: 1
             } = AccountView.render("show.json", %{user: user, skip_visibility_check: true})
    end

    test "shows unread_conversation_count only to the account owner" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, _activity} =
        CommonAPI.post(other_user, %{
          status: "Hey @#{user.nickname}.",
          visibility: "direct"
        })

      user = User.get_cached_by_ap_id(user.ap_id)

      assert AccountView.render("show.json", %{user: user, for: other_user})[:pleroma][
               :unread_conversation_count
             ] == nil

      assert AccountView.render("show.json", %{user: user, for: user})[:pleroma][
               :unread_conversation_count
             ] == 1
    end

    test "shows unread_count only to the account owner" do
      user = insert(:user)

      for _index <- 1..7 do
        insert(:notification, user: user, activity: insert(:note_activity))
      end

      other_user = insert(:user)

      user = User.get_cached_by_ap_id(user.ap_id)

      assert AccountView.render(
               "show.json",
               %{user: user, for: other_user}
             )[:pleroma][:unread_notifications_count] == nil

      assert AccountView.render(
               "show.json",
               %{user: user, for: user}
             )[:pleroma][:unread_notifications_count] == 7
    end

    test "shows email only to the account owner" do
      user = insert(:user)
      other_user = insert(:user)

      user = User.get_cached_by_ap_id(user.ap_id)

      assert AccountView.render(
               "show.json",
               %{user: user, for: other_user}
             )[:pleroma][:email] == nil

      assert AccountView.render(
               "show.json",
               %{user: user, for: user}
             )[:pleroma][:email] == user.email
    end
  end

  test "shows accepts_email_list only to the account owner" do
    user = insert(:user)
    other_user = insert(:user)

    user = User.get_cached_by_ap_id(user.ap_id)

    assert AccountView.render(
             "show.json",
             %{user: user, for: other_user}
           )[:pleroma][:accepts_email_list] == nil

    assert AccountView.render(
             "show.json",
             %{user: user, for: user}
           )[:pleroma][:accepts_email_list] == user.accepts_email_list
  end

  describe "hiding birthday" do
    test "doesn't show birthday if hidden" do
      user =
        insert(:user, %{
          birthday: "2001-02-12",
          show_birthday: false
        })

      other_user = insert(:user)

      user = User.get_cached_by_ap_id(user.ap_id)

      assert AccountView.render(
               "show.json",
               %{user: user, for: other_user}
             )[:birthday] == nil
    end

    test "shows hidden birthday to the account owner" do
      user =
        insert(:user, %{
          birthday: "2001-02-12",
          show_birthday: false
        })

      user = User.get_cached_by_ap_id(user.ap_id)

      assert AccountView.render(
               "show.json",
               %{user: user, for: user}
             )[:birthday] == nil
    end
  end

  describe "follow requests counter" do
    test "shows zero when no follow requests are pending" do
      user = insert(:user)

      assert %{follow_requests_count: 0} =
               AccountView.render("show.json", %{user: user, for: user})

      other_user = insert(:user)
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{follow_requests_count: 0} =
               AccountView.render("show.json", %{user: user, for: user})
    end

    test "shows non-zero when follow requests are pending" do
      user = insert(:user, is_locked: true)

      assert %{locked: true} = AccountView.render("show.json", %{user: user, for: user})

      other_user = insert(:user)
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{locked: true, follow_requests_count: 1} =
               AccountView.render("show.json", %{user: user, for: user})
    end

    test "decreases when accepting a follow request" do
      user = insert(:user, is_locked: true)

      assert %{locked: true} = AccountView.render("show.json", %{user: user, for: user})

      other_user = insert(:user)
      {:ok, other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{locked: true, follow_requests_count: 1} =
               AccountView.render("show.json", %{user: user, for: user})

      {:ok, _other_user} = CommonAPI.accept_follow_request(other_user, user)

      assert %{locked: true, follow_requests_count: 0} =
               AccountView.render("show.json", %{user: user, for: user})
    end

    test "decreases when rejecting a follow request" do
      user = insert(:user, is_locked: true)

      assert %{locked: true} = AccountView.render("show.json", %{user: user, for: user})

      other_user = insert(:user)
      {:ok, other_user, user, _activity} = CommonAPI.follow(other_user, user)

      assert %{locked: true, follow_requests_count: 1} =
               AccountView.render("show.json", %{user: user, for: user})

      {:ok, _other_user} = CommonAPI.reject_follow_request(other_user, user)

      assert %{locked: true, follow_requests_count: 0} =
               AccountView.render("show.json", %{user: user, for: user})
    end

    test "shows non-zero when historical unapproved requests are present" do
      user = insert(:user, is_locked: true)

      assert %{locked: true} = AccountView.render("show.json", %{user: user, for: user})

      other_user = insert(:user)
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      {:ok, user} = User.update_and_set_cache(user, %{is_locked: false})

      assert %{locked: false, follow_requests_count: 1} =
               AccountView.render("show.json", %{user: user, for: user})
    end
  end

  test "uses mediaproxy urls when it's enabled (regardless of media preview proxy state)" do
    clear_config([:media_proxy, :enabled], true)
    clear_config([:media_preview_proxy, :enabled])

    user =
      insert(:user,
        avatar: %{"url" => [%{"href" => "https://evil.website/avatar.png"}]},
        banner: %{"url" => [%{"href" => "https://evil.website/banner.png"}]},
        emoji: %{"joker_smile" => "https://evil.website/society.png"}
      )

    with media_preview_enabled <- [false, true] do
      clear_config([:media_preview_proxy, :enabled], media_preview_enabled)

      rendered = AccountView.render("show.json", %{user: user, skip_visibility_check: true})

      assert Enum.all?(rendered, fn
               {key, url} when key in [:avatar, :avatar_static, :header, :header_static] ->
                 String.starts_with?(url, Pleroma.Web.Endpoint.url())

               {:emojis, emojis} ->
                 Enum.all?(emojis, fn %{url: url, static_url: static_url} ->
                   String.starts_with?(url, Pleroma.Web.Endpoint.url()) &&
                     String.starts_with?(static_url, Pleroma.Web.Endpoint.url())
                 end)

               _ ->
                 true
             end)
    end
  end

  test "renders mute expiration date" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, _user_relationships} =
      User.mute(user, other_user, %{notifications: true, duration: 24 * 60 * 60})

    %{
      mute_expires_at: mute_expires_at
    } = AccountView.render("show.json", %{user: other_user, for: user, mutes: true})

    assert DateTime.diff(
             mute_expires_at,
             DateTime.utc_now() |> DateTime.add(24 * 60 * 60)
           ) in -3..3
  end
end
