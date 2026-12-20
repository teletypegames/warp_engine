D = Steep::Diagnostic

target :engine do
  signature "sig", "steep/stubs"
  check "app", "lib"
  ignore "lib/generators/warp_engine/install/templates"
  collection_config "rbs_collection.yaml"
  configure_code_diagnostics(D::Ruby.strict) do |severity|
    severity[D::Ruby::UndeclaredMethodDefinition] = :error
    severity[D::Ruby::FallbackAny] = :error
    severity[D::Ruby::UnknownConstant] = :error
  end
end
