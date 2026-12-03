# Project: Unfathomably private qualification
# File: qualification-marker.exs
# Purpose: Bind private qualification to its actual repository and namespace.
# Responsibilities: Guard marker creation before application startup.
# Does not start Pleroma, create databases or expose repository credentials.

root = System.fetch_env!("UNFATHOMABLY_QUALIFICATION_ROOT")
path = System.fetch_env!("UNFATHOMABLY_QUALIFICATION_MARKER")
repo = Application.fetch_env!(:pleroma, Pleroma.Repo)
uploads = Pleroma.Config.get([Pleroma.Uploaders.Local, :uploads], "test/uploads") |> Path.expand()

marker = %{
  schema: 1,
  root: root,
  namespace: File.read_link!("/proc/self/ns/net"),
  parent_namespace: System.fetch_env!("PARENT_NAMESPACE"),
  database: repo[:database],
  port: repo[:port],
  uploads: uploads
}

Pleroma.QualificationSafety.assert_path!(root, path)

Pleroma.QualificationSafety.validate!(
  Map.new(marker, fn {key, value} -> {Atom.to_string(key), value} end),
  repo,
  marker.namespace,
  root,
  uploads
)

File.write!(path, Jason.encode!(marker), [:exclusive])

# end of qualification-marker.exs
