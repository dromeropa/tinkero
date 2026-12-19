-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Tinkero's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Tinkero default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Disable Tinkero's default touchpad gestures. Add your own in hypr/input.lua.
-- omarchy_default_gestures = false

-- Load Tinkero defaults.
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Tinkero's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })
