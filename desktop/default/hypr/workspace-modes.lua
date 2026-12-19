-- The layouts omarchy-hyprland-workspace-layout-toggle and -default save: each file
-- they write, and each change they make live, calls this.

require("default.hypr.helpers")

function o.workspace_mode(spec)
  -- The default for every workspace that has no mode of its own, chosen under
  -- Appearance > Workspace Layout.
  if spec.default then
    hl.config({ general = { layout = spec.default } })
    return
  end

  hl.workspace_rule({ workspace = tostring(spec.workspace), layout = spec.mode })
end
