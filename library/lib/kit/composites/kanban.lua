-- Multi-column Kanban workflow board with priority badges, add-card button,
-- and left/right card movement between lanes.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local badge = require("lib.kit.composites.badge").make
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local props = require("lib.kit.props")
local read = props.read


local TONES = {
  accent = "accent_bg",
  success = "success_bg",
  warning = "warning_bg",
  error = "error_bg",
  destructive = "destructive_bg",
}

local M = {}

function M.make(spec)
  spec = spec or {}
  local columns_changed = props.handler(spec, "on_columns_changed", "on_changed")
  local W = spec.width or 760
  local H = spec.height or 360
  local init_cols = {}
  for c, col in ipairs(spec.columns or {}) do
    local cards = {}
    for k, card in ipairs(col.cards or {}) do
      cards[k] = { id = card.id or ("c" .. c .. "_" .. k), title = card.title, tag = card.tag, tone = card.tone }
    end
    init_cols[c] = { id = col.id or ("col_" .. c), title = col.title, tone = col.tone, cards = cards }
  end
  local cols_sig = morf.signal("kit.kanban.cols." .. tostring(spec), init_cols)
  local rev = morf.signal("kit.kanban.rev." .. tostring(spec), 0)
  local next_card = 100

  local function clone_cols(src)
    local out = {}
    for c, col in ipairs(src) do
      local cards = {}
      for k, card in ipairs(col.cards) do cards[k] = card end
      out[c] = { id = col.id, title = col.title, tone = col.tone, cards = cards }
    end
    return out
  end

  local function move_card(from_col, card_idx, delta)
    local cols = clone_cols(cols_sig:get())
    local to_col = from_col + delta
    if to_col < 1 or to_col > #cols then return end
    local card = table.remove(cols[from_col].cards, card_idx)
    if not card then return end
    cols[to_col].cards[#cols[to_col].cards + 1] = card
    cols_sig:set(cols)
    rev:set(rev:get() + 1)
    if columns_changed then columns_changed(cols) end
  end

  local function add_card(col_idx, title)
    local cols = clone_cols(cols_sig:get())
    if not cols[col_idx] then return end
    next_card = next_card + 1
    cols[col_idx].cards[#cols[col_idx].cards + 1] = {
      id = "card_" .. next_card,
      title = title or ("Task #" .. next_card),
      tag = "New", tone = cols[col_idx].tone or "accent",
    }
    cols_sig:set(cols)
    rev:set(rev:get() + 1)
    if columns_changed then columns_changed(cols) end
  end

  local board_row = ui.Row { gap = 12, anchors = { fill = true } }
  local built = {}

  local function rebuild()
    rev:get()
    local cols = cols_sig:get()
    props.untracked(function()
      for _, n in ipairs(built) do ui.destroy(n, true) end
      built = {}
      local n = math.max(1, #cols)
      local function lane_w() return math.max(160, math.floor((read(W) - (n - 1) * 12) / n)) end

      for c, col in ipairs(cols) do
        local card_list = { gap = 8, x = 10, y = 46, width = function() return lane_w() - 20 end }
        for k, card in ipairs(col.cards) do
          local tk = card.tone and TONES[card.tone] or nil
          local move_btns = { anchors = { right = true, bottom = true, right_margin = 6, bottom_margin = 6 }, gap = 2 }
          if c > 1 then
            move_btns[#move_btns + 1] = widgets.button {
              id = spec.id and (spec.id .. "-left-" .. c .. "-" .. k) or nil,
              icon = "arrow_back", variant = "flat", width = 24, height = 24,
              accessible_name = "Move left", on_clicked = function() move_card(c, k, -1) end }
          end
          if c < n then
            move_btns[#move_btns + 1] = widgets.button {
              id = spec.id and (spec.id .. "-right-" .. c .. "-" .. k) or nil,
              icon = "arrow_forward", variant = "flat", width = 24, height = 24,
              accessible_name = "Move right", on_clicked = function() move_card(c, k, 1) end }
          end
          local card_props = {
            id = spec.id and (spec.id .. "-card-" .. card.id) or nil,
            width = function() return lane_w() - 20 end, height = 66,
            radius = function() return math.min(tokens.shape("card_radius") or 10, 10) end,
            color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
            widgets.label { x = 12, y = 10, width = function() return lane_w() - 44 end,
              text = tostring(card.title or ""), variant = "heading", elide = "right" },
          }
          if card.tag then
            card_props[#card_props + 1] = ui.Rect { x = 12, y = 37,
              width = math.max(40, #tostring(card.tag) * 7 + 14), height = 20,
              radius = function() return math.min(tokens.shape("button_radius") or 6, 6) end,
              color = function()
                local base = tk and tokens.color(tk)() or tokens.color("accent_bg")()
                return base:alpha(style.dark() and 0.22 or 0.15)
              end,
              ui.Text { anchors = { fill = true }, text = tostring(card.tag), font_size = 11, font_weight = 600,
                color = function() return tk and tokens.color(card.tone)() or tokens.color("accent")() end,
                horizontal_alignment = "center", vertical_alignment = "center" } }
          end
          card_props[#card_props + 1] = ui.Row(move_btns)
          card_list[#card_list + 1] = ui.Rect(card_props)
        end

        local lane = ui.Rect {
          width = lane_w, height = H, clip = true,
          radius = function() return tokens.shape("card_radius") or 12 end,
          color = function() return tokens.color("window_fg")():alpha(style.dark() and 0.05 or 0.04) end,
          border_width = 1, border_color = tokens.color("border"),
          ui.Item { width = lane_w, height = 40,
            widgets.label { x = 12, anchors = { vertical_center = true }, text = col.title or "",
              variant = "heading" },
            badge { count = #col.cards, show_zero = true, tone = col.tone or "neutral",
              anchors = { right = true, right_margin = 40, vertical_center = true } },
            widgets.button { id = spec.id and (spec.id .. "-add-" .. c) or nil,
              icon = "add", variant = "flat circular", width = 26, height = 26,
              anchors = { right = true, right_margin = 8, vertical_center = true },
              accessible_name = "Add card to " .. (col.title or ""),
              on_clicked = function() add_card(c) end } },
          ui.Column(card_list),
        }
        built[#built + 1] = lane
        ui.reparent(lane, board_row)
      end
    end)
  end

  local root = ui.Item {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = H, board_row,
  }
  morf.effect("kit.kanban.render." .. tostring(root), rebuild, { owner = root })

  local handle = {
    node = root,
    columns = function() return cols_sig:get() end,
    move = move_card,
    add = add_card,
  }
  require("lib.kit.props").keep(root, handle)
  return root, handle
end

return M
