D = Steep::Diagnostic

target :seams do
  signature "sig", "steep/stubs"

  check "app/modules/access.rb",
        "app/modules/core/lib/storage.rb",
        "app/modules/access/lib/policy.rb",
        "app/modules/catalog/lib/images.rb",
        "app/modules/ci.rb",
        "app/modules/ci/lib/scm.rb",
        "app/modules/clients/lib/store_registry.rb",
        "app/modules/feeds/sync/lib/transport.rb",
        "app/modules/feeds/shared/lib/base.rb"

  library "uri", "pathname"

  configure_code_diagnostics(D::Ruby.default)
end
