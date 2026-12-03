# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.MRF do
  require Logger
  import Pleroma.Web.Utils.Guards, only: [not_empty_string: 1]

  @behaviour Pleroma.Web.ActivityPub.MRF.PipelineFiltering

  @mrf_config_descriptions [
    %{
      group: :pleroma,
      key: :mrf,
      tab: :mrf,
      label: "MRF",
      type: :group,
      description: "General MRF settings",
      children: [
        %{
          key: :policies,
          type: [:module, {:list, :module}],
          description:
            "A list of MRF policies enabled. Module names are shortened (removed leading `Pleroma.Web.ActivityPub.MRF.` part), but on adding custom module you need to use full name.",
          suggestions: {:list_behaviour_implementations, Pleroma.Web.ActivityPub.MRF.Policy}
        },
        %{
          key: :transparency,
          label: "MRF transparency",
          type: :boolean,
          description:
            "Make the content of your Message Rewrite Facility settings public (via nodeinfo)"
        },
        %{
          key: :transparency_exclusions,
          label: "MRF transparency exclusions",
          type: {:list, :tuple},
          key_placeholder: "instance",
          value_placeholder: "reason",
          description:
            "Exclude specific instance names from MRF transparency. The use of the exclusions feature will be disclosed in nodeinfo as a boolean value. You can also provide a reason for excluding these instance names. The instances and reasons won't be publicly disclosed.",
          suggestions: [
            "exclusion.com"
          ]
        }
      ]
    }
  ]

  @default_description %{
    label: "",
    description: ""
  }

  @required_description_keys [:key, :related_policy]

  def filter_one(policy, message) do
    Code.ensure_loaded(policy)

    should_plug_history? =
      if function_exported?(policy, :history_awareness, 0) do
        policy.history_awareness()
      else
        :manual
      end
      |> Kernel.==(:auto)

    if not should_plug_history? do
      policy.filter(message)
    else
      main_result = policy.filter(message)

      with {_, {:ok, main_message}} <- {:main, main_result},
           {_,
            %{
              "formerRepresentations" => %{
                "orderedItems" => [_ | _]
              }
            }} = {_, object} <- {:object, message["object"]},
           {_, {:ok, new_history}} <-
             {:history,
              Pleroma.Object.Updater.for_each_history_item(
                object["formerRepresentations"],
                object,
                fn item ->
                  with {:ok, filtered} <- policy.filter(Map.put(message, "object", item)) do
                    {:ok, filtered["object"]}
                  else
                    e -> e
                  end
                end
              )} do
        {:ok, put_in(main_message, ["object", "formerRepresentations"], new_history)}
      else
        {:main, _} -> main_result
        {:object, _} -> main_result
        {:history, e} -> e
      end
    end
  end

  def filter(policies, %{} = message) do
    message = normalize_recipient_collections(message)

    policies
    |> Enum.reduce({:ok, message}, fn
      policy, {:ok, message} -> filter_one(policy, message)
      _, error -> error
    end)
  end

  def filter(%{} = object), do: get_policies() |> filter(object)

  @recipient_collection_fields ["to", "cc", "bto", "bcc", "audience"]

  defp normalize_recipient_collections(message) do
    message = normalize_recipient_fields(message)

    case Map.get(message, "object") do
      object when is_map(object) -> Map.put(message, "object", normalize_recipient_fields(object))
      _ -> message
    end
  end

  defp normalize_recipient_fields(message) do
    Enum.reduce(@recipient_collection_fields, message, fn field, acc ->
      case Map.fetch(acc, field) do
        {:ok, value} -> Map.put(acc, field, normalize_recipient_collection(value))
        :error -> acc
      end
    end)
  end

  # Numeric object keys can be a PHP artifact of sparse arrays after deduplication.
  defp normalize_recipient_collection(value) when is_map(value) and map_size(value) > 0 do
    case Enum.reduce_while(value, [], fn {key, item}, acc ->
           case recipient_index(key) do
             {:ok, index} -> {:cont, [{index, item} | acc]}
             :error -> {:halt, :not_an_array}
           end
         end) do
      :not_an_array ->
        value

      entries ->
        indices = Enum.map(entries, &elem(&1, 0))

        if length(indices) == length(Enum.uniq(indices)) do
          entries
          |> Enum.sort_by(&elem(&1, 0))
          |> Enum.map(&elem(&1, 1))
        else
          value
        end
    end
  end

  defp normalize_recipient_collection(value), do: value

  defp recipient_index(index) when is_integer(index) and index >= 0, do: {:ok, index}

  defp recipient_index(index) when is_binary(index) and byte_size(index) in 1..19 do
    # Bound parsing so arbitrary property names do not create huge integers.
    case Integer.parse(index) do
      {value, ""} when value >= 0 ->
        if Integer.to_string(value) == index, do: {:ok, value}, else: :error

      _ ->
        :error
    end
  end

  defp recipient_index(_index), do: :error

  def id_filter(policies, id) when is_binary(id) do
    policies
    |> Enum.filter(&function_exported?(&1, :id_filter, 1))
    |> Enum.all?(& &1.id_filter(id))
  end

  def id_filter(id) when is_binary(id), do: get_policies() |> id_filter(id)

  @impl true
  def pipeline_filter(%{} = message, meta) do
    object = meta[:object_data]
    ap_id = message["object"]

    if object && ap_id do
      with {:ok, message} <- filter(Map.put(message, "object", object)) do
        meta = Keyword.put(meta, :object_data, message["object"])
        {:ok, Map.put(message, "object", ap_id), meta}
      else
        {err, message} -> {err, message, meta}
      end
    else
      {err, message} = filter(message)

      {err, message, meta}
    end
  end

  def get_policies do
    Pleroma.Config.get([:mrf, :policies], [])
    |> get_policies()
    |> Enum.concat([Pleroma.Web.ActivityPub.MRF.HashtagPolicy])
  end

  @doc """
  Builds a predicate for hosts allowed by the active SimplePolicy lists.

  Delivery and authorized-fetch checks use the same compiled patterns as the
  inbound policy. When SimplePolicy is disabled, these lists do not gate hosts.
  """
  def instance_filter do
    if Pleroma.Web.ActivityPub.MRF.SimplePolicy in get_policies() do
      rejected_domains = simple_policy_domains(:reject)
      accepted_domains = simple_policy_domains(:accept)

      fn
        host when is_binary(host) ->
          not subdomain_match?(rejected_domains, host) and
            (accepted_domains == [] or subdomain_match?(accepted_domains, host))

        _host ->
          false
      end
    else
      &is_binary/1
    end
  end

  def instance_allowed?(host), do: instance_filter().(host)

  defp simple_policy_domains(key) do
    Pleroma.Config.get([:mrf_simple, key], [])
    |> List.wrap()
    |> instance_list_from_tuples()
    |> subdomains_regex()
  end

  defp get_policies(policy) when is_atom(policy), do: [policy]
  defp get_policies(policies) when is_list(policies), do: policies
  defp get_policies(_), do: []

  @spec subdomains_regex([String.t()]) :: [Regex.t()]
  def subdomains_regex(domains) when is_list(domains) do
    for domain <- domains do
      domain = normalize_domain_for_matching(domain)

      # Only a leading wildcard is syntax; configured domain text stays literal.
      target =
        case domain do
          "*." <> rest -> "(.*\\.)?" <> Regex.escape(rest)
          _ -> Regex.escape(domain)
        end

      ~r<^#{target}$>i
    end
  end

  # Match Unicode and A-label spellings as the same DNS hostname without
  # changing the URL that the caller will fetch. Wildcards are not IDNA labels.
  defp normalize_domain_for_matching(domain) when is_binary(domain) do
    wildcard = if String.starts_with?(domain, "*."), do: "*.", else: ""
    hostname = String.replace_prefix(domain, wildcard, "")

    case :idna.encode(String.to_charlist(hostname)) do
      encoded when is_list(encoded) -> wildcard <> List.to_string(encoded)
      _other -> domain
    end
  rescue
    _error -> domain
  catch
    # IDNA reports invalid labels with exits as well as exceptions. Legacy
    # block patterns still need a literal match rather than crashing the caller.
    :exit, _reason -> domain
  end

  defp normalize_domain_for_matching(domain), do: domain

  @spec subdomain_match?([Regex.t()], String.t()) :: boolean()
  def subdomain_match?(domains, host) do
    host = normalize_domain_for_matching(host)
    Enum.any?(domains, fn domain -> Regex.match?(domain, host) end)
  end

  @spec instance_list_from_tuples([{String.t(), String.t()}]) :: [String.t()]
  def instance_list_from_tuples(list) do
    Enum.map(list, fn
      {instance, _} -> instance
      instance when is_binary(instance) -> instance
    end)
  end

  @spec normalize_instance_list(list()) :: [{String.t(), String.t()}]
  def normalize_instance_list(list) do
    Enum.map(list, fn
      {host, reason} when not_empty_string(host) and not_empty_string(reason) -> {host, reason}
      {host, _reason} when not_empty_string(host) -> {host, ""}
      host when not_empty_string(host) -> {host, ""}
      value -> raise "Invalid MRF config: #{inspect(value)}"
    end)
  end

  def describe(policies) do
    {:ok, policy_configs} =
      policies
      |> Enum.reduce({:ok, %{}}, fn
        policy, {:ok, data} ->
          {:ok, policy_data} = policy.describe()
          {:ok, Map.merge(data, policy_data)}

        _, error ->
          error
      end)

    mrf_policies =
      get_policies()
      |> Enum.map(fn policy -> to_string(policy) |> String.split(".") |> List.last() end)

    exclusions = Pleroma.Config.get([:mrf, :transparency_exclusions])

    base =
      %{
        mrf_policies: mrf_policies,
        exclusions: exclusions != []
      }
      |> Map.merge(policy_configs)

    {:ok, base}
  end

  def describe, do: get_policies() |> describe()

  def config_descriptions do
    Pleroma.Web.ActivityPub.MRF.Policy
    |> Pleroma.Docs.Generator.list_behaviour_implementations()
    |> config_descriptions()
  end

  def config_descriptions(policies) do
    Enum.reduce(policies, @mrf_config_descriptions, fn policy, acc ->
      Code.ensure_loaded(policy)

      if function_exported?(policy, :config_description, 0) do
        description =
          @default_description
          |> Map.merge(policy.config_description())
          |> Map.put(:group, :pleroma)
          |> Map.put(:tab, :mrf)
          |> Map.put(:type, :group)

        if Enum.all?(@required_description_keys, &Map.has_key?(description, &1)) do
          [description | acc]
        else
          Logger.warning(
            "#{policy} config description doesn't have one or all required keys #{inspect(@required_description_keys)}"
          )

          acc
        end
      else
        Logger.debug(
          "#{policy} is excluded from config descriptions, because does not implement `config_description/0` method."
        )

        acc
      end
    end)
  end
end
