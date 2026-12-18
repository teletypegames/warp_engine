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
        "app/modules/catalog/lib/event.rb",
        "app/modules/feeds/shared/lib/base.rb",
        "app/modules/feeds/shared/lib/delivery.rb",
        "app/modules/feeds/shared/lib/delivery_log.rb",
        "app/modules/feeds/shared/lib/publishing.rb",
        "app/modules/feeds/activity_pub/lib/reply.rb",
        "app/modules/admin/lib/api/principal.rb",
        "app/modules/admin/lib/api/authenticator.rb",
        "app/modules/local/lib/provider.rb",
        "app/modules/local/lib/providers.rb"

  library "uri", "pathname", "fileutils"

  configure_code_diagnostics(D::Ruby.default)
end
