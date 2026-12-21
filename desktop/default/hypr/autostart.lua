hl.on("hyprland.start", function()
  -- Slow app launch fix -- set systemd and D-Bus activation vars before
  -- starting session services.
  -- Without sh's own "_", which uwsm does not take back when the session ends.
  hl.exec_cmd("env -u _ dbus-update-activation-environment --systemd --all")

  hl.exec_cmd("omarchy-launch-shell")
  hl.exec_cmd("tinkero-provision --session")
  -- An agent session armed with `omarchy agent resume set` reopens here, at a Tinkero login only.
  hl.exec_cmd("omarchy-agent-resume login")
  hl.exec_cmd("omarchy-hyprland-software-rendering")
  hl.exec_cmd(o.launch("omarchy-hyprland-monitor-watch"))

  -- Run post-boot hooks after startup config has loaded.
  hl.exec_cmd("sleep 2 && omarchy-hook post-boot")
end)
