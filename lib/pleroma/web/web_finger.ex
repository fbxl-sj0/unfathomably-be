# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably BE
# File: web_finger.ex
# Purpose: Publish local account discovery and resolve remote WebFinger documents.
# Responsibilities: Parse discovery links and validate remote account identity.
# This file does not fetch actor profiles or handle ActivityPub inbox delivery.

defmodule Pleroma.Web.WebFinger do
  alias Pleroma.HTTP
  alias Pleroma.HTTP.BoundedLookup
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Marketplace
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Federator.Publisher
  alias Pleroma.Web.XML
  alias Pleroma.XmlBuilder
  require Logger

  # Discovery documents should not consume unbounded memory before XML/JSON parsing.
  @max_remote_discovery_bytes 1_048_576
  @lookup_timeout 10_000

  def host_meta do
    base_url = Endpoint.url()

    {
      :XRD,
      %{xmlns: "http://docs.oasis-open.org/ns/xri/xrd-1.0"},
      {
        :Link,
        %{
          rel: "lrdd",
          type: "application/xrd+xml",
          template: "#{base_url}/.well-known/webfinger?resource={uri}"
        }
      }
    }
    |> XmlBuilder.to_doc()
  end

  def webfinger(resource, fmt) when is_binary(resource) and fmt in ["XML", "JSON"] do
    if server_prefix_resource?(resource) do
      {:ok, represent_server(fmt)}
    else
      user_webfinger(resource, fmt)
    end
  end

  def webfinger(_resource, fmt) when fmt in ["XML", "JSON"],
    do: {:error, "Couldn't find user"}

  defp user_webfinger(resource, fmt) do
    host = Pleroma.Web.Endpoint.host()

    domains =
      [host, Pleroma.Config.get([__MODULE__, :domain])]
      |> Enum.filter(&is_binary/1)
      |> Enum.flat_map(fn domain -> [domain, ascii_webfinger_domain(domain)] end)
      |> Enum.uniq()
      |> Enum.map(&Regex.escape/1)
      |> Enum.join("|")

    # ActivityPub handles are Unicode identifiers in practice. Marks are
    # included so decomposed characters remain resolvable, while punctuation
    # stays limited to the characters already accepted for local nicknames.
    regex =
      ~r/\A(?:acct:)?(?<username>(?:[\p{L}\p{N}\p{M}_.-]|%[0-9A-Fa-f]{2})+)@(?:#{domains})\z/ui

    with %{"username" => username} <- Regex.named_captures(regex, resource),
         {:ok, username} <- decode_webfinger_nickname(username),
         %User{} = user <- get_local_user_by_webfinger_nickname(username) do
      represent_local_user(user, fmt)
    else
      _e ->
        with %User{} = user <- User.get_cached_by_ap_id(resource) do
          represent_local_user(user, fmt)
        else
          _e ->
            {:error, "Couldn't find user"}
        end
    end
  end

  defp decode_webfinger_nickname(username) do
    with true <- String.valid?(username),
         nickname <- URI.decode(username),
         true <- String.valid?(nickname),
         true <- Regex.match?(~r/\A[\p{L}\p{N}\p{M}_.-]+\z/u, nickname) do
      {:ok, nickname}
    else
      _ -> {:error, :invalid_webfinger_nickname}
    end
  end

  # A cached actor URI is not proof that this server owns the account. Internal
  # actors without a public nickname must not acquire an empty acct: subject.
  # Keep the marketplace alias available through its explicit nickname mapping.
  defp represent_local_user(%User{local: true} = user, fmt) do
    nickname = Marketplace.webfinger_nickname(user)

    if is_binary(nickname) and String.trim(nickname) != "" do
      {:ok, represent_user(user, fmt)}
    else
      {:error, "Couldn't find user"}
    end
  end

  defp represent_local_user(_user, _fmt), do: {:error, "Couldn't find user"}

  defp represent_server("JSON") do
    %{
      "subject" => server_prefix(),
      "links" => [
        %{
          "rel" => "https://www.w3.org/ns/activitystreams#Service",
          "type" => "application/activity+json",
          "href" => Marketplace.service_actor_ap_id()
        }
      ]
    }
  end

  defp represent_server("XML") do
    {
      :XRD,
      %{xmlns: "http://docs.oasis-open.org/ns/xri/xrd-1.0"},
      [
        {:Subject, server_prefix()},
        {:Link,
         %{
           rel: "https://www.w3.org/ns/activitystreams#Service",
           type: "application/activity+json",
           href: Marketplace.service_actor_ap_id()
         }}
      ]
    }
    |> XmlBuilder.to_doc()
  end

  # FEP-d556 defines the resource as the server prefix, not an arbitrary local
  # URL. Keep this comparison strict so a profile, object, query, or fragment
  # cannot be mistaken for the server-level actor request.
  defp server_prefix_resource?(resource) when is_binary(resource) do
    resource_uri = URI.parse(resource)
    endpoint_uri = URI.parse(Endpoint.url())

    is_binary(resource_uri.scheme) and
      is_binary(resource_uri.host) and
      String.downcase(resource_uri.scheme) == String.downcase(endpoint_uri.scheme) and
      String.downcase(resource_uri.host) == String.downcase(endpoint_uri.host) and
      effective_port(resource_uri) == effective_port(endpoint_uri) and
      resource_uri.path in [nil, "", "/"] and
      is_nil(resource_uri.userinfo) and
      is_nil(resource_uri.query) and
      is_nil(resource_uri.fragment)
  rescue
    URI.Error -> false
  end

  defp server_prefix do
    endpoint_uri = URI.parse(Endpoint.url())

    endpoint_uri
    |> Map.put(:path, "/")
    |> Map.put(:query, nil)
    |> Map.put(:fragment, nil)
    |> URI.to_string()
  end

  defp effective_port(%URI{port: port}) when is_integer(port), do: port
  defp effective_port(%URI{scheme: "https"}), do: 443
  defp effective_port(%URI{scheme: "http"}), do: 80
  defp effective_port(_uri), do: nil

  # Marketplace peers conventionally discover their instance actor as
  # `instance@host`, while the local account uses an internal nickname to keep
  # that public alias unavailable to ordinary registrations. Prefer an existing
  # service actor for the alias, but keep the normal user lookup as a fallback
  # for older instances that already have a local `instance` account.
  defp get_local_user_by_webfinger_nickname(username) do
    if username == Marketplace.service_actor_webfinger_nickname() do
      User.get_cached_by_ap_id(Marketplace.service_actor_ap_id()) ||
        User.get_cached_by_nickname(username)
    else
      User.get_cached_by_nickname(username)
    end
  end

  defp gather_links(%User{} = user) do
    [
      %{
        "rel" => "http://webfinger.net/rel/profile-page",
        "type" => "text/html",
        "href" => user.ap_id
      }
    ] ++
      Publisher.gather_webfinger_links(user) ++
      gather_activity_intent_links() ++
      Pleroma.Diaspora.webfinger_links(user)
  end

  defp gather_activity_intent_links do
    if Pleroma.Federation.enabled?() do
      endpoint = Pleroma.Web.Endpoint.url()

      [
        %{
          "rel" => "https://w3id.org/fep/3b86/Follow",
          "template" => endpoint <> "/activitypub/externalInteraction?uri={object}"
        },
        %{
          "rel" => "https://w3id.org/fep/3b86/Create",
          "template" => endpoint <> "/share?url={object}"
        }
      ]
    else
      []
    end
  end

  defp gather_aliases(%User{} = user) do
    [user.ap_id | List.wrap(user.also_known_as)]
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
  end

  def represent_user(user, "JSON") do
    %{
      "subject" => webfinger_subject(user),
      "aliases" => gather_aliases(user),
      "links" => gather_links(user)
    }
  end

  def represent_user(user, "XML") do
    aliases =
      user
      |> gather_aliases()
      |> Enum.map(&{:Alias, &1})

    links =
      gather_links(user)
      |> Enum.map(fn link -> {:Link, link} end)

    {
      :XRD,
      %{xmlns: "http://docs.oasis-open.org/ns/xri/xrd-1.0"},
      [
        {:Subject, webfinger_subject(user)}
      ] ++ aliases ++ links
    }
    |> XmlBuilder.to_doc()
  end

  def domain do
    Pleroma.Config.get([__MODULE__, :domain]) || Pleroma.Web.Endpoint.host()
  end

  defp webfinger_subject(user) do
    nickname = Marketplace.webfinger_nickname(user)
    host = domain()

    if is_binary(nickname) and is_binary(host) do
      username = URI.encode(nickname, &URI.char_unreserved?/1)
      "acct:#{username}@#{ascii_webfinger_domain(host)}"
    else
      "acct:#{nickname}@#{host}"
    end
  end

  defp ascii_webfinger_domain(domain) when is_binary(domain) do
    domain
    |> String.to_charlist()
    |> :idna.encode()
    |> to_string()
    |> String.downcase()
  rescue
    _ -> domain
  end

  defp ascii_webfinger_domain(domain), do: domain

  defp webfinger_from_xml(body) do
    with {:ok, doc} <- XML.parse_document(body) do
      subject = XML.string_from_xpath("//Subject", doc)

      subscribe_address =
        ~s{//Link[@rel="http://ostatus.org/schema/1.0/subscribe"]/@template}
        |> XML.string_from_xpath(doc)

      ap_id =
        XML.string_from_xpath(
          ~s{//Link[@rel="self" and @type="application/activity+json"]/@href},
          doc
        ) ||
          XML.string_from_xpath(
            ~s{//Link[@rel="self" and @type='application/ld+json; profile="https://www.w3.org/ns/activitystreams"']/@href},
            doc
          )

      data = %{"subject" => subject, "ap_id" => ap_id}
      data = put_webfinger_value(data, "subscribe_address", subscribe_address)

      {:ok, data}
    end
  end

  defp webfinger_from_json(body) do
    with {:ok, %{} = doc} <- Jason.decode(body) do
      links = if is_list(doc["links"]), do: Enum.filter(doc["links"], &is_map/1), else: []

      data =
        Enum.reduce(links, %{"subject" => doc["subject"]}, fn link, data ->
          case {link["type"], link["rel"]} do
            {"application/activity+json", "self"} ->
              put_webfinger_value(data, "ap_id", link["href"])

            {"application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\"", "self"} ->
              put_webfinger_value(data, "ap_id", link["href"])

            {nil, "http://ostatus.org/schema/1.0/subscribe"} ->
              put_webfinger_value(data, "subscribe_address", link["template"])

            _ ->
              Logger.debug("Unhandled type: #{inspect(link["type"])}")
              data
          end
        end)

      {:ok, data}
    else
      {:error, %Jason.DecodeError{}} = error ->
        # An intermediary that ignores Vary: Accept can return XRD with a JRD
        # content type. Keep the XML fallback narrow and use the hardened parser.
        if xrd_webfinger_body?(body), do: webfinger_from_xml(body), else: error

      {:ok, _} ->
        {:error, :invalid_webfinger}
    end
  end

  # A malformed sibling must not erase an earlier usable discovery link. Keep
  # nonblank values unchanged because actor identifiers are compared exactly.
  defp put_webfinger_value(data, "subscribe_address", value) when is_binary(value) do
    if safe_subscribe_template?(value), do: Map.put(data, "subscribe_address", value), else: data
  end

  defp put_webfinger_value(data, key, value) when is_binary(value) do
    if String.trim(value) == "", do: data, else: Map.put_new(data, key, value)
  end

  defp put_webfinger_value(data, _key, _value), do: data

  defp safe_subscribe_template?(value) when is_binary(value) do
    with true <- String.valid?(value),
         true <- value != "" and String.trim(value) == value,
         false <-
           Enum.any?(String.to_charlist(value), fn char -> char <= 0x20 or char == 0x7F end),
         %URI{scheme: scheme, host: host, userinfo: nil} <- URI.parse(value),
         true <- is_binary(scheme) and is_binary(host) and host != "",
         true <- String.downcase(scheme) in ["http", "https"],
         true <- not is_nil(HTTP.RedirectCredentials.origin(value)) do
      true
    else
      _ -> false
    end
  rescue
    _ -> false
  end

  defp xrd_webfinger_body?(body) when is_binary(body) do
    prefix = binary_part(body, 0, min(byte_size(body), 256))
    :binary.match(prefix, "<XRD") != :nomatch
  end

  def get_template_from_xml(body) do
    xpath = "//Link[@rel='lrdd']/@template"

    with {_, {:ok, doc}} <- {:xml_parse, XML.parse_document(body)},
         {_, template} when template != nil <-
           {:find_template, XML.string_from_xpath(xpath, doc)} do
      {:ok, template}
    else
      error -> {:error, error}
    end
  end

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)
  def find_lrdd_template(domain) do
    @cachex.fetch!(:host_meta_cache, domain, fn _ ->
      {:commit, fetch_lrdd_template(domain)}
    end)
  rescue
    e -> {:error, "Cachex error: #{inspect(e)}"}
  end

  defp fetch_lrdd_template(domain) do
    # WebFinger is restricted to HTTPS - https://tools.ietf.org/html/rfc7033#section-9.1
    meta_url = "https://#{domain}/.well-known/host-meta"

    with {:ok, %{status: status, body: body}} when status in 200..299 <-
           HTTP.get(meta_url, [],
             pool: :federation,
             public_only: true,
             adapter: [max_body: @max_remote_discovery_bytes]
           ) do
      get_template_from_xml(body)
    else
      error ->
        Logger.debug(
          "Can't find LRDD template in #{Pleroma.Helpers.UriHelper.log_safe_url(meta_url)}: #{Pleroma.Helpers.UriHelper.log_safe_text(error)}"
        )

        {:error, :lrdd_not_found}
    end
  end

  defp get_address_from_domain(domain, account)
       when is_binary(domain) and is_binary(account) do
    with {:ok, normalized_domain} <- normalize_webfinger_domain(domain),
         {:ok, resource} <- normalize_webfinger_resource(account, domain, normalized_domain) do
      encoded_account =
        resource
        # RFC 7033 section 4.1 requires '&' and '=' within a resource value
        # to be encoded. A URL fragment must also remain data, not truncate
        # the WebFinger request URI.
        |> URI.encode(&(&1 not in [?&, ?=, ?#] and URI.char_unescaped?(&1)))
        |> String.replace("[", "%5B")
        |> String.replace("]", "%5D")

      case find_lrdd_template(normalized_domain) do
        {:ok, template} ->
          String.replace(template, "{uri}", encoded_account)

        _ ->
          "https://#{normalized_domain}/.well-known/webfinger?resource=#{encoded_account}"
      end
    end
  end

  defp get_address_from_domain(_, _), do: {:error, :webfinger_no_domain}

  defp normalize_webfinger_resource(account, domain, normalized_domain) do
    case URI.parse(account) do
      %URI{scheme: scheme} = uri when scheme in ["http", "https"] ->
        # Actor URL resources are already identifiers, not account handles.
        # Resolve discovery on the normalized host without adding acct: or
        # changing the URL's path, query, or exact identity.
        if is_binary(uri.host) and uri.host != "" and is_nil(uri.userinfo) and
             valid_webfinger_authority?(uri) do
          {:ok, account}
        else
          {:error, :webfinger_invalid_domain}
        end

      _ ->
        normalize_acct_resource(account, domain, normalized_domain)
    end
  end

  defp normalize_acct_resource(account, domain, normalized_domain) do
    resource = if String.starts_with?(account, "acct:"), do: account, else: "acct:#{account}"
    domain_marker = "@" <> domain

    if String.contains?(resource, domain_marker) do
      {:ok, String.replace(resource, domain_marker, "@" <> normalized_domain, global: false)}
    else
      {:error, :webfinger_invalid_domain}
    end
  end

  defp normalize_webfinger_domain(domain) do
    uri = URI.parse("https://#{String.trim(domain)}/")

    if uri.scheme == "https" and is_binary(uri.host) and uri.host != "" and
         valid_webfinger_authority?(uri) and is_nil(uri.userinfo) and uri.path == "/" and
         is_nil(uri.query) and is_nil(uri.fragment) do
      normalize_webfinger_authority(uri)
    else
      {:error, :webfinger_invalid_domain}
    end
  rescue
    _ -> {:error, :webfinger_invalid_domain}
  end

  # RFC 7565 requires A-labels in acct URI hosts. Use the same canonical
  # authority for the network request and the account resource.
  defp normalize_webfinger_authority(%URI{host: host, authority: authority, port: port}) do
    if String.contains?(host, ":") do
      {:ok, authority}
    else
      ascii_host =
        host
        |> String.to_charlist()
        |> :idna.encode()
        |> to_string()
        |> String.downcase()

      # URI.parse/1 supplies HTTPS's default port even when it was absent from
      # the handle. Adding it to an acct resource changes the account identity.
      # Only preserve a port that was explicitly present in the authority.
      authority = if authority == host, do: ascii_host, else: "#{ascii_host}:#{port}"
      {:ok, authority}
    end
  rescue
    _ -> {:error, :webfinger_invalid_domain}
  catch
    :exit, _ -> {:error, :webfinger_invalid_domain}
  end

  # URI.parse can leave a malformed port in authority while still extracting
  # a host. Only canonical host[:port] authorities may become fetch targets.
  defp valid_webfinger_authority?(%URI{host: host, authority: authority, port: port}) do
    host = bracket_ipv6_host(host)

    (is_nil(port) or port in 1..65_535) and
      (authority == host or (is_integer(port) and authority == "#{host}:#{port}"))
  end

  # An acct resource ends at its host (RFC 7565). Keep malformed domain
  # suffixes intact so authority validation rejects them before HTTP. Actor
  # URL resources use their parsed authority, even when their path contains @.
  defp webfinger_host(account) when is_binary(account) do
    case URI.parse(account) do
      %URI{scheme: scheme} when scheme in ["http", "https"] ->
        uri_authority(account)

      _ ->
        case String.split(account, "@") do
          [_name, host] -> host
          _ -> nil
        end
    end
  end

  # Discovery includes host-meta and may verify a delegated handle. Keep
  # the entire lookup under one deadline so that each leg cannot renew it.
  @spec finger(String.t(), pos_integer()) :: {:ok, map()} | {:error, any()} | :error
  def finger(account, timeout \\ @lookup_timeout) do
    case BoundedLookup.run(fn -> do_finger(account, true) end, timeout) do
      {:ok, result} ->
        result

      {:error, :lookup_timeout} ->
        Logger.warning("WebFinger lookup timed out", timeout_ms: timeout)
        {:error, :timeout}

      {:error, _reason} = error ->
        error
    end
  end

  defp do_finger(account, follow_redirects) do
    account =
      account
      |> String.replace(~r/\p{C}+/u, " ")
      |> String.trim()
      |> String.trim_leading("@")

    domain = webfinger_host(account)

    with address when is_binary(address) <- get_address_from_domain(domain, account),
         {:ok, %{status: status, body: body, headers: headers}} when status in 200..299 <-
           HTTP.get(
             address,
             [
               {"accept", "application/jrd+json, application/json, application/xrd+xml;q=0.9"}
             ],
             pool: :federation,
             public_only: true,
             adapter: [max_body: @max_remote_discovery_bytes]
           ) do
      case List.keyfind(headers, "content-type", 0) do
        {_, content_type} ->
          case Pleroma.Web.MediaType.match(content_type, [
                 {"application", "xrd+xml"},
                 {"application", "xml"},
                 {"application", "jrd+json"},
                 {"application", "json"}
               ]) do
            {"application", subtype, _} when subtype in ~w(xrd+xml xml) ->
              webfinger_from_xml(body)

            {"application", subtype, _} when subtype in ~w(jrd+json json) ->
              webfinger_from_json(body)

            nil ->
              {:error, {:content_type, content_type}}
          end

        _ ->
          {:error, {:content_type, nil}}
      end
      |> case do
        {:ok, data} ->
          if follow_redirects do
            validate_webfinger(address, data)
          else
            {:ok, data}
          end

        error ->
          error
      end
    else
      {:ok, %{status: status}} when is_integer(status) ->
        Logger.debug("Couldn't finger #{account}: HTTP status #{status}")
        {:error, {:http_status, status}}

      {:error, reason} = error ->
        Logger.debug("Couldn't finger #{account}: #{webfinger_transport_error(reason)}")

        error

      _unexpected ->
        Logger.debug("Couldn't finger #{account}: invalid response")
        {:error, :invalid_webfinger_response}
    end
  end

  defp webfinger_transport_error(reason) when is_atom(reason),
    do: "transport error #{reason}"

  defp webfinger_transport_error({reason, _details}) when is_atom(reason),
    do: "transport error #{reason}"

  defp webfinger_transport_error(%{__struct__: module}) when is_atom(module),
    do: "transport error #{inspect(module)}"

  defp webfinger_transport_error(_reason), do: "transport error"

  defp validate_webfinger(request_url, %{"subject" => "acct:" <> acct = subject} = data) do
    with [name, acct_host] <- String.split(acct, "@"),
         true <- String.trim(name) != "" and String.trim(acct_host) != "",
         resolved_url when is_binary(resolved_url) <-
           get_address_from_domain(webfinger_host(acct), subject),
         true <- resolved_webfinger_matches?(request_url, resolved_url, data) do
      {:ok, data}
    else
      _ -> {:error, {:webfinger_invalid, request_url, data}}
    end
  end

  defp validate_webfinger(url, data), do: {:error, {:webfinger_invalid, url, data}}

  defp uri_authority(uri) when is_binary(uri) do
    case URI.parse(uri) do
      %URI{host: host, port: port, scheme: scheme} when is_binary(host) and host != "" ->
        host
        |> bracket_ipv6_host()
        |> maybe_append_port(port, scheme)

      _ ->
        nil
    end
  rescue
    URI.Error -> nil
  end

  defp bracket_ipv6_host(host) do
    if String.contains?(host, ":") and not String.starts_with?(host, "[") do
      "[#{host}]"
    else
      host
    end
  end

  defp maybe_append_port(authority, port, scheme)
       when is_integer(port) and is_binary(scheme) do
    default_port = if scheme == "https", do: 443, else: 80
    if port == default_port, do: authority, else: "#{authority}:#{port}"
  end

  defp maybe_append_port(authority, _port, _scheme), do: authority

  defp resolved_webfinger_matches?(request_url, resolved_url, _data)
       when request_url == resolved_url do
    true
  end

  defp resolved_webfinger_matches?(
         request_url,
         resolved_url,
         %{"subject" => "acct:" <> acct} = data
       ) do
    case webfinger_url_match_status(request_url, resolved_url) do
      true ->
        true

      :refetch ->
        with {:ok, %{"subject" => "acct:" <> new_acct} = new_data} <- do_finger(acct, false),
             true <- acct == new_acct,
             true <- webfinger_data_matches?(data, new_data) do
          true
        else
          _ -> false
        end
    end
  end

  defp resolved_webfinger_matches?(request_url, resolved_url, _data)
       when is_binary(request_url) and is_binary(resolved_url) do
    webfinger_url_match_status(request_url, resolved_url) == true
  end

  defp webfinger_url_match_status(request_url, resolved_url) do
    # A custom handle can live on another domain. That domain must independently
    # confirm the same subject and self link; do_finger/2 disables further
    # delegation so an untrusted answer cannot start an unbounded lookup chain.
    if String.downcase(request_url) == String.downcase(resolved_url),
      do: true,
      else: :refetch
  end

  defp webfinger_data_matches?(%{"ap_id" => ap_id}, %{"ap_id" => ap_id})
       when is_binary(ap_id) and ap_id != "" do
    true
  end

  defp webfinger_data_matches?(_data, _new_data), do: false
end

# end of web_finger.ex
