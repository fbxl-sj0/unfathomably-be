# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.CommonFields do
  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.Web.ActivityPub.ObjectValidators.AttachmentValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.PlaceValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.TagValidator

  # Activities and Objects, except (Create)ChatMessage
  defmacro message_fields do
    quote bind_quoted: binding() do
      field(:type, :string)
      field(:id, ObjectValidators.ObjectID, primary_key: true)

      field(:to, ObjectValidators.Recipients, default: [])
      field(:cc, ObjectValidators.Recipients, default: [])
      field(:bto, ObjectValidators.Recipients, default: [])
      field(:bcc, ObjectValidators.Recipients, default: [])
      field(:audience, ObjectValidators.Recipients, default: [])
    end
  end

  defmacro activity_fields do
    quote bind_quoted: binding() do
      field(:object, ObjectValidators.ObjectID)
      field(:actor, ObjectValidators.ObjectID)
    end
  end

  # All objects except Answer and ChatMessage
  defmacro object_fields do
    quote bind_quoted: binding() do
      field(:content, :string)
      field(:htmlMfm, :boolean)

      field(:published, ObjectValidators.DateTime)
      field(:updated, ObjectValidators.DateTime)
      field(:emoji, ObjectValidators.Emoji, default: %{})
      embeds_many(:attachment, AttachmentValidator)
    end
  end

  # Basically objects that aren't ChatMessage and Answer
  defmacro status_object_fields do
    quote bind_quoted: binding() do
      # Objects retain actor for legacy ActivityPub compatibility. Validators
      # keep actor and attributedTo synchronized where the object type requires it.
      field(:actor, ObjectValidators.ObjectID)
      field(:attributedTo, ObjectValidators.ObjectID)

      embeds_many(:tag, TagValidator)

      field(:name, :string)
      field(:summary, :string)

      field(:context, :string)

      field(:sensitive, :boolean, default: false)
      field(:commentsEnabled, :boolean, default: true)
      field(:replies_count, :integer, default: 0)
      field(:like_count, :integer, default: 0)
      field(:announcement_count, :integer, default: 0)
      field(:quotes_count, :integer, default: 0)
      field(:language, ObjectValidators.LanguageCode)
      field(:inReplyTo, ObjectValidators.ObjectID)
      field(:quote, ObjectValidators.ObjectID)
      field(:quoteUrl, ObjectValidators.ObjectID)
      field(:quoteAuthorization, ObjectValidators.ObjectID)
      field(:replyAuthorization, ObjectValidators.ObjectID)
      field(:quoteRequest, ObjectValidators.ObjectID)
      field(:quoteState, :string)
      field(:quoteTargetActor, ObjectValidators.ObjectID)
      field(:interactionPolicy, :map)
      field(:url, ObjectValidators.BareUri)

      field(:likes, {:array, ObjectValidators.ObjectID}, default: [])
      field(:announcements, {:array, ObjectValidators.ObjectID}, default: [])
    end
  end

  defmacro event_object_fields do
    quote bind_quoted: binding() do
      field(:startTime, ObjectValidators.DateTime)
      field(:endTime, ObjectValidators.DateTime)
      field(:displayEndTime, :boolean)

      field(:joinMode, :string)
      field(:eventStatus, :string)
      field(:eventAttendanceMode, :string)
      field(:category, :string)
      field(:maximumAttendeeCapacity, :integer)
      field(:remainingAttendeeCapacity, :integer)
      field(:participantCount, :integer)
      field(:isOnline, :boolean)
      field(:onlineAddress, :string)
      field(:timezone, :string)

      embeds_one(:location, PlaceValidator)

      field(:participation_count, :integer, default: 0)
      field(:participations, {:array, ObjectValidators.ObjectID}, default: [])
      field(:participation_request_count, :integer, default: 0)
    end
  end
end
