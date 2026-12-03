# Unfathomably BE
# ----------------
#
# File: 20260923040000_add_atproto_engagement_checkpoint.exs
#
# Purpose:
#   Let bounded Bluesky engagement scans visit older exported posts fairly.
#
# Responsibilities:
#   - record when a local AT post was last checked for likes
#   - index the oldest-checkpoint and newest-post scan paths
#
# This file intentionally does NOT store a network firehose or remote likes.

defmodule Pleroma.Repo.Migrations.AddAtprotoEngagementCheckpoint do
  use Ecto.Migration

  @local_posts "local = true AND collection = 'app.bsky.feed.post' AND ap_object_id IS NOT NULL"

  def change do
    alter table(:atproto_records) do
      add(:last_engagement_checked_at, :utc_datetime_usec)
    end

    create(
      index(:atproto_records, [:last_engagement_checked_at, :indexed_at],
        where: @local_posts,
        name: :atproto_local_engagement_scan_idx
      )
    )

    create(
      index(:atproto_records, [:indexed_at],
        where: @local_posts,
        name: :atproto_local_engagement_recent_idx
      )
    )
  end
end

# end of 20260923040000_add_atproto_engagement_checkpoint.exs
