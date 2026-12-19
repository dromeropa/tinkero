-- Opaque windows, even those Omarchy makes transparent by default.
o.window({ tag = "transparent-window" }, { opacity = "1 1" })
-- But not the ones that Super + Backspace makes transparent.
o.window({ tag = "transparent" }, { opacity = "0.985 0.96" })
