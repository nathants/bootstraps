#!/bin/bash
set -xeuo pipefail

if ! which set-opt &>/dev/null; then
    curl --fail --no-progress-meter https://raw.githubusercontent.com/nathants/bootstraps/280b3e39a5addca597538548dd9d3e3148a6c3cd/set_opt.sh | sudo tee /usr/bin/set-opt >/dev/null
    sudo chmod +x /usr/bin/set-opt
fi

# fs.file-max and kernel.pid_max are left alone: systemd already raises both to their maximum at boot
sudo mkdir -p /etc/sysctl.d
set-opt /etc/sysctl.d/99-sysctl.conf 'fs.pipe-max-size '            '= 5242880'
set-opt /etc/sysctl.d/99-sysctl.conf 'fs.inotify.max_user_watches ' '= 3240674'
set-opt /etc/sysctl.d/99-sysctl.conf 'net.core.somaxconn '          '= 65535'

# limits.conf applies only to pam logins, including the pam session of each systemd user manager
sudo mkdir -p /etc/security
set-opt /etc/security/limits.conf '* - nofile '     '3240674'
set-opt /etc/security/limits.conf '* - memlock '    'unlimited'
set-opt /etc/security/limits.conf '* - nproc '      'unlimited'
set-opt /etc/security/limits.conf 'root - nofile '  '3240674'
set-opt /etc/security/limits.conf 'root - memlock ' 'unlimited'
set-opt /etc/security/limits.conf 'root - nproc '   'unlimited'

# system services get their limits from systemd instead
sudo mkdir -p /etc/systemd/system.conf.d
printf '[Manager]\nDefaultLimitNOFILE=3240674\nDefaultLimitMEMLOCK=infinity\nDefaultLimitNPROC=infinity\n' | sudo tee /etc/systemd/system.conf.d/limits.conf >/dev/null

# user managers inherit the rest from limits.conf, but lower their services' soft nofile to 1024
sudo mkdir -p /etc/systemd/user.conf.d
printf '[Manager]\nDefaultLimitNOFILE=3240674\n' | sudo tee /etc/systemd/user.conf.d/limits.conf >/dev/null

sudo systemctl daemon-reexec # services started from now on get the new limits, running ones keep theirs until restarted
sudo sysctl --system # apply without reboot
