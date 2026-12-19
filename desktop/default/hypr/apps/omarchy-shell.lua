-- Window and layer rules for the Omarchy Quickshell surfaces. The
-- shell-wide bar / menu / popouts are layer-shell.

-- Keep the bar instant: no layer-shell fade/slide animation.
hl.layer_rule({ match = { namespace = "omarchy-bar" }, no_anim = true, animation = "none" })

-- Launcher, image selector, emojis, clipboard overlays, the OSD, reminders,
-- and keyboard-driven panels should pop without compositor layer
-- animations. Overlays open as soon as their scale is ready, without a
-- compositor fade or slide. Panels keep their own QML opacity transition
-- for normal open/close, and skip it for panel handoff.
hl.layer_rule({ match = { namespace = "^(omarchy-menu|omarchy-image-selector|omarchy-emojis|omarchy-clipboard|omarchy-keyboard-panel|omarchy-osd|omarchy-reminders)$" }, no_anim = true, animation = "none" })

-- The cover of a shell restart hands the desktop to the background layer. A
-- compositor fade on either only dips the screen toward the empty desktop.
hl.layer_rule({ match = { namespace = "omarchy-background" }, no_anim = true, animation = "none" })

-- The shutdown cover fades itself in before poweroff/reboot.
hl.layer_rule({ match = { namespace = "omarchy-shutdown" }, no_anim = true, animation = "none" })

-- The restart cover is a still of the screen it covers and fades itself out.
hl.layer_rule({ match = { namespace = "omarchy-restart-cover" }, no_anim = true, animation = "none" })
