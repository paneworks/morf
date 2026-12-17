-- AdwPreferencesRow: the row every other row is: its `title` (markup with
-- `use_markup`; text a pointer can select with `title_selectable`),
-- nothing at its ends unless given (`prefix`, `suffix`), as the row frame
-- says (lib.kit.composites.rows).
--
--     local node, row = composites.preferences_row { title = "Plain" }
local rows = require("lib.kit.composites.rows")

return function(spec)
  return rows.frame(spec or {}, {})
end
