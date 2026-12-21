# frozen_string_literal: true

require 'voxpupuli/acceptance/spec_helper_acceptance'

configure_beaker do |host|
  # sysctl is untestable in docker
  install_puppet_module_via_pmt_on(host, 'puppet-augeasproviders_sysctl') unless host['hypervisor'] == 'docker'

  host.install_package('puppet-bolt') if bolt_supported?(host)

  if fact_on(host, 'os.family') == 'Debian'
    # APT required for Debian based systems where `$redis::manage_repo` is `true`
    install_puppet_module_via_pmt_on(host, 'puppetlabs-apt')
  end
end

# Let redis listen on extra ports and use per-instance runtime directories on
# SELinux hosts, with the types the policy gives the default instance
def allow_redis_on_selinux(ports)
  return unless fact('os.selinux.enabled').to_s == 'true'

  redis = (fact('os.release.major').to_i > 9) ? 'valkey' : 'redis'

  default.install_package('policycoreutils-python-utils')
  port_type = shell("semanage port -l | awk '$2 == \"tcp\" && / 6379,/ {print $1; exit}'").stdout.strip
  ports.each do |port|
    shell("semanage port -a -t #{port_type} -p tcp #{port} || semanage port -m -t #{port_type} -p tcp #{port}")
  end
  run_type = shell("matchpathcon -n /run/#{redis} | cut -d: -f3").stdout.strip
  # EL10 wants /run and older releases /var/run, because of their equivalency rules
  run_spec = "#{redis}-server-[0-9]+(/.*)?"
  shell("matchpathcon -n /run/#{redis}-server-#{ports.first} | grep -q ':#{run_type}:' || " \
        "semanage fcontext -a -t #{run_type} '/run/#{run_spec}' || " \
        "semanage fcontext -a -t #{run_type} '/var/run/#{run_spec}'")
end
