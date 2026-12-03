# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: app.ex
# Purpose: Manage OAuth applications and registered callbacks for Unfathomably.
# Responsibilities: Validate callback URIs and manage application ownership and lifetime.
# Does not authenticate users or perform provider requests.

defmodule Pleroma.Web.OAuth.App do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token

  # The three registered text columns are PostgreSQL varchar(255). Count Unicode
  # code points, not grapheme clusters, and reject unstoreable values instead of
  # truncating names or changing the identity of a registered callback.
  @text_column_limit 255

  @unsafe_redirect_schemes ~w[about blob chrome chrome-extension data file intent javascript vbscript view-source]
  @unsafe_redirect_characters ~r/[\x00-\x20\x7F\\]/

  # A generated URL-safe secret cannot start with this marker. The encoded
  # digest fits the existing varchar column, and readers can still verify
  # legacy credentials during a rolling update.
  @secret_digest_prefix "sha256$"

  @type t :: %__MODULE__{}
  @derive {Inspect, except: [:client_secret, :issued_client_secret]}

  schema "apps" do
    field(:client_name, :string)
    field(:redirect_uris, :string)
    field(:scopes, {:array, :string}, default: [])
    field(:website, :string)
    field(:client_id, :string)
    field(:client_secret, :string, redact: true)
    field(:issued_client_secret, :string, virtual: true, redact: true)
    field(:trusted, :boolean, default: false)

    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)

    has_many(:oauth_authorizations, Pleroma.Web.OAuth.Authorization, on_delete: :delete_all)
    has_many(:oauth_tokens, Pleroma.Web.OAuth.Token, on_delete: :delete_all)

    timestamps()
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(struct, params) do
    params = normalize_redirect_uris_param(params)

    cast(struct, params, [:client_name, :redirect_uris, :scopes, :website, :trusted, :user_id])
    |> validate_text_column(:client_name)
    |> validate_text_column(:website)
    |> validate_text_column(:redirect_uris)
    |> validate_change(:redirect_uris, fn :redirect_uris, uris ->
      if Enum.all?(String.split(uris), &safe_redirect_uri?/1) do
        []
      else
        [redirect_uris: "contains an unsafe or malformed callback URI"]
      end
    end)
  end

  defp validate_text_column(changeset, field) do
    changeset =
      validate_change(changeset, field, fn field, value ->
        if String.valid?(value) and :binary.match(value, <<0>>) == :nomatch do
          []
        else
          [{field, "must be valid UTF-8 text without null bytes"}]
        end
      end)

    # Direct internal callers may supply bytes that did not pass a JSON decoder.
    # Do not ask the Unicode length validator to process an invalid string.
    case fetch_change(changeset, field) do
      {:ok, value} when is_binary(value) ->
        if String.valid?(value) do
          validate_length(changeset, field, max: @text_column_limit, count: :codepoints)
        else
          changeset
        end

      _ ->
        changeset
    end
  end

  defp normalize_redirect_uris_param(%{} = params) do
    case params do
      %{redirect_uris: redirect_uris} when is_list(redirect_uris) ->
        Map.put(params, :redirect_uris, normalize_redirect_uris(redirect_uris))

      %{"redirect_uris" => redirect_uris} when is_list(redirect_uris) ->
        Map.put(params, "redirect_uris", normalize_redirect_uris(redirect_uris))

      _ ->
        params
    end
  end

  defp normalize_redirect_uris(redirect_uris) when is_list(redirect_uris) do
    redirect_uris
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("\n")
  end

  @doc "Checks a requested OAuth redirect against the app's registered URIs."
  @spec redirect_uri_allowed?(t(), String.t()) :: boolean()
  def redirect_uri_allowed?(%__MODULE__{redirect_uris: redirect_uris}, requested)
      when is_binary(redirect_uris) and is_binary(requested) do
    safe_redirect_uri?(requested) and
      redirect_uris
      |> String.split()
      |> Enum.any?(fn registered ->
        safe_redirect_uri?(registered) and
          (requested == registered or loopback_redirect_match?(registered, requested))
      end)
  end

  def redirect_uri_allowed?(_, _), do: false

  # OAuth native clients use custom schemes, so a web-only allowlist would
  # break legitimate callbacks. Reject browser-active and local-file schemes
  # instead, and require ordinary HTTP(S) callbacks to name a real host.
  @doc "Checks that an OAuth callback cannot invoke browser-active or local-file schemes."
  def safe_redirect_uri?("."), do: true

  def safe_redirect_uri?(uri) when is_binary(uri) do
    # Browsers normalize backslashes and discard some control characters in
    # special-scheme URLs differently from URI.parse/1. Do not validate one
    # destination and then let the browser navigate to a different one.
    if String.valid?(uri) and not Regex.match?(@unsafe_redirect_characters, uri) do
      case URI.parse(uri) do
        %URI{scheme: scheme, host: host, userinfo: nil} when is_binary(scheme) ->
          scheme = String.downcase(scheme)

          cond do
            scheme in @unsafe_redirect_schemes -> false
            scheme in ["http", "https"] -> is_binary(host) and host != ""
            true -> true
          end

        _ ->
          false
      end
    else
      false
    end
  rescue
    URI.Error -> false
  end

  def safe_redirect_uri?(_uri), do: false

  # RFC 8252 allows a native app to choose its loopback listener port at runtime.
  # Compare the original URI text so path, query, host, and any empty components
  # cannot change under URI normalization. This exception does not apply to DNS
  # names, custom schemes, or HTTPS callbacks.
  @loopback_redirect ~r/\A(?<origin>http:\/\/(?:127\.0\.0\.1|\[::1\]))(?::(?<port>[0-9]{1,5}))?(?<tail>(?:\/[^#]*|\?[^#]*)?)\z/

  defp loopback_redirect_match?(registered, requested) do
    with %{"origin" => origin, "port" => registered_port, "tail" => tail} <-
           Regex.named_captures(@loopback_redirect, registered),
         %{"origin" => ^origin, "port" => requested_port, "tail" => ^tail} <-
           Regex.named_captures(@loopback_redirect, requested),
         true <- valid_loopback_port?(registered_port),
         true <- valid_loopback_port?(requested_port) do
      true
    else
      _ -> false
    end
  end

  defp valid_loopback_port?(nil), do: true
  defp valid_loopback_port?(""), do: true

  defp valid_loopback_port?(port) do
    port = String.to_integer(port)
    port >= 1 and port <= 65_535
  end

  @spec register_changeset(t(), map()) :: Ecto.Changeset.t()
  def register_changeset(struct, params \\ %{}) do
    changeset =
      struct
      |> changeset(params)
      |> validate_required([:client_name, :redirect_uris, :scopes])

    if changeset.valid? do
      changeset
      |> put_change(
        :client_id,
        Pleroma.Crypto.Random.urlsafe(:high)
      )
      |> put_change(
        :client_secret,
        Pleroma.Crypto.Random.urlsafe(:high)
      )
    else
      changeset
    end
  end

  @spec create(map()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def create(params) do
    changeset = register_changeset(%__MODULE__{}, params)

    if changeset.valid? and Pleroma.Config.get([:oauth2, :hash_new_client_secrets], true) do
      secret = get_change(changeset, :client_secret)

      changeset
      |> put_change(:client_secret, encode_secret(secret))
      |> put_change(:issued_client_secret, secret)
      |> Repo.insert()
    else
      Repo.insert(changeset)
    end
  end

  @doc "Returns the credential issued at creation or a readable legacy credential."
  def client_secret_for_response(%__MODULE__{issued_client_secret: secret})
      when is_binary(secret),
      do: secret

  def client_secret_for_response(%__MODULE__{client_secret: @secret_digest_prefix <> _}),
    do: nil

  def client_secret_for_response(%__MODULE__{client_secret: secret}), do: secret

  @doc "Verifies a submitted client secret against its stored representation."
  def client_secret_matches?(
        %__MODULE__{client_secret: @secret_digest_prefix <> _ = stored},
        secret
      )
      when is_binary(secret) do
    Plug.Crypto.secure_compare(stored, encode_secret(secret))
  end

  def client_secret_matches?(%__MODULE__{client_secret: stored}, secret)
      when is_binary(stored) and is_binary(secret),
      do: Plug.Crypto.secure_compare(stored, secret)

  def client_secret_matches?(_, _), do: false

  # These credentials are generated from high-entropy random bytes. A fast
  # digest is appropriate for these secrets and keeps token exchanges cheap.
  defp encode_secret(secret) do
    @secret_digest_prefix <> Base.url_encode64(:crypto.hash(:sha256, secret), padding: false)
  end

  @spec update(pos_integer(), map()) :: {:ok, t()} | {:error, Ecto.Changeset.t()} | nil
  def update(id, params) do
    with %__MODULE__{} = app <- Repo.get(__MODULE__, id) do
      app
      |> changeset(params)
      |> validate_required([:scopes])
      |> Repo.update()
    end
  end

  @doc """
  Gets app by attrs or create new with attrs.
  Updates the attrs if needed.
  """
  @spec get_or_make(map()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def get_or_make(attrs) do
    with %__MODULE__{} = app <- Repo.get_by(__MODULE__, client_name: attrs.client_name) do
      __MODULE__.update(app.id, Map.take(attrs, [:scopes, :website]))
    else
      _e ->
        create(attrs)
    end
  end

  @spec get_or_make(map(), list(String.t())) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def get_or_make(attrs, scopes) when scopes in [nil, []] do
    get_or_make(attrs)
  end

  def get_or_make(attrs, scopes) do
    attrs
    |> Map.put(:scopes, scopes)
    |> get_or_make()
  end

  @spec search(map()) :: {:ok, [t()], non_neg_integer()}
  def search(params) do
    query = from(a in __MODULE__)

    query =
      if params[:client_name] do
        from(a in query, where: a.client_name == ^params[:client_name])
      else
        query
      end

    query =
      if params[:client_id] do
        from(a in query, where: a.client_id == ^params[:client_id])
      else
        query
      end

    query =
      if Map.has_key?(params, :trusted) do
        from(a in query, where: a.trusted == ^params[:trusted])
      else
        query
      end

    query =
      from(u in query,
        limit: ^params[:page_size],
        offset: ^((params[:page] - 1) * params[:page_size])
      )

    count = Repo.aggregate(__MODULE__, :count, :id)

    {:ok, Repo.all(query), count}
  end

  @spec get_user_apps(User.t()) :: {:ok, [t()], non_neg_integer()}
  def get_user_apps(%User{id: user_id}) do
    from(a in __MODULE__, where: a.user_id == ^user_id)
    |> Repo.all()
  end

  @spec destroy(pos_integer()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def destroy(id) do
    with %__MODULE__{} = app <- Repo.get(__MODULE__, id) do
      destroy_app(app)
    end
  end

  defp destroy_app(%__MODULE__{} = app) do
    tokens = Token.Query.get_by_app(app.id) |> Repo.all()

    with {:ok, app} <- Repo.delete(app) do
      Enum.each(tokens, &Pleroma.Web.Streamer.close_streams_by_oauth_token/1)
      {:ok, app}
    end
  end

  @spec errors(Ecto.Changeset.t()) :: map()
  def errors(changeset) do
    Enum.reduce(changeset.errors, %{}, fn
      {:client_name, {error, _}}, acc ->
        Map.put(acc, :name, error)

      {key, {error, _}}, acc ->
        Map.put(acc, key, error)
    end)
  end

  @spec maybe_update_owner(Token.t()) :: :ok
  def maybe_update_owner(%Token{app_id: app_id, user_id: user_id}) when not is_nil(user_id) do
    Repo.transaction(fn ->
      app =
        from(app in __MODULE__,
          where: app.id == ^app_id,
          lock: "FOR UPDATE"
        )
        |> Repo.one()

      owner_ids =
        from(token in Token,
          where: token.app_id == ^app_id and not is_nil(token.user_id),
          distinct: true,
          limit: 2,
          select: token.user_id
        )
        |> Repo.all()

      owner_id =
        case owner_ids do
          [owner_id] -> owner_id
          _ -> nil
        end

      if app && app.user_id != owner_id do
        app
        |> change(user_id: owner_id)
        |> Repo.update()
      end
    end)

    :ok
  end

  def maybe_update_owner(_), do: :ok

  @spec remove_orphans(pos_integer()) :: :ok
  def remove_orphans(limit \\ 100) do
    fifteen_mins_ago = DateTime.add(DateTime.utc_now(), -900, :second)

    Repo.transaction(fn ->
      from(a in __MODULE__,
        where: is_nil(a.user_id) and a.inserted_at < ^fifteen_mins_ago,
        limit: ^limit
      )
      |> Repo.all()
      |> Enum.each(&destroy_app/1)
    end)

    :ok
  end
end

# end of app.ex
