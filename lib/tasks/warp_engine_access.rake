namespace :warp_engine do
  namespace :access do
    subject = lambda do
      type, id = WarpEngine::Tasks.env!("SUBJECT", "Class:id, e.g. AdminUser:1").split(":", 2)
      record = type.to_s.safe_constantize&.find_by(id: id)
      record || WarpEngine::Tasks.fail!("No such person: #{ENV["SUBJECT"]}")
    end

    desc "Give a role to a person (SUBJECT=AdminUser:1 ROLE=admin)"
    task grant: :environment do
      role = WarpEngine::Tasks.env!("ROLE")
      WarpEngine::Access::RoleService.new.grant(subject: subject.call, role: role)
      puts "#{ENV["SUBJECT"]} has the role #{role}"
    rescue WarpEngine::Access::RoleService::UnknownRole => error
      WarpEngine::Tasks.fail!(error.message)
    end

    desc "Take a role back from a person (SUBJECT=AdminUser:1 ROLE=editor)"
    task revoke: :environment do
      role = WarpEngine::Tasks.env!("ROLE")
      had = WarpEngine::Access::RoleService.new.revoke(subject: subject.call, role: role)
      puts had ? "#{ENV["SUBJECT"]} no longer has the role #{role}" : "#{ENV["SUBJECT"]} did not have the role #{role}"
    rescue WarpEngine::Access::RoleService::LastFullRole => error
      WarpEngine::Tasks.fail!(error.message)
    end

    desc "Print what each role may do on each resource (* only on the person's own software)"
    task matrix: :environment do
      WarpEngine::Tasks.fail!("There is no access_control block") unless WarpEngine.config.access_control.enabled?
      puts WarpEngine::Access::MatrixService.new.lines
    end

    desc "Check that every ActiveAdmin page has a resource in the permission catalogue"
    task check: :environment do
      WarpEngine::Tasks.fail!("There is no access_control block") unless WarpEngine.config.access_control.enabled?
      WarpEngine::Tasks.fail!("There is no ActiveAdmin") unless defined?(ActiveAdmin)
      ActiveAdmin.application.load!
      uncovered = WarpEngine::Access::AdminAuthorization.uncovered
      WarpEngine::Tasks.fail!("Not in the catalogue, nobody can open: #{uncovered.join(", ")}") if uncovered.any?
      puts "Every admin page has a resource"
    end

    desc "List the software nobody owns: a role that covers only the own software cannot change it"
    task owners: :environment do
      puts WarpEngine::Catalog::SoftwareRepository.by_name.select { |software| software.owner_id.nil? }.map(&:name)
    end
  end
end
