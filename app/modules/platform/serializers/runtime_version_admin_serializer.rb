module WarpEngine
  class Platform
    # Admin API view of a WarpEngine::Platform::RuntimeVersion: id, runtime name and
    # version, source, path, size, the installed components (+kind+ and
    # +key+), the number of releases bound to it, and timestamps.
    class RuntimeVersionAdminSerializer < Blueprinter::Base
      identifier :id
      fields :name, :version, :source, :path
      field :size_bytes, name: :sizeBytes
      field(:components) { |version| version.runtime_components.map { |component| { kind: component.kind, key: component.key } } }
      field(:releases) { |version| version.releases.count }
      include WarpEngine::Admin::Timestamps
    end
  end
end
