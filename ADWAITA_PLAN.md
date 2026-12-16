# PLAN: libadwaita parity in morf-kit

Every non-deprecated libadwaita widget and helper, rebuilt in morf. The
behaviour goes in Rust (`crates/engine/morf-kit`) and the look in Lua (a
theme's skin), so any theme can draw all of it. Each item says where the
work lives, what to build, how to prove it landed, and where to stop. Each
item lands as its own commits and keeps the tree green. The testing rules of
`PLAN.md` §0 apply unchanged.

Target: the libadwaita API reference at
`gnome.pages.gitlab.gnome.org/libadwaita/doc/main` (1.11.alpha when read,
2026-10-25).

## 0. What parity means here

The layers are the ones morf already has:

| Layer | Lives in | Owns |
| --- | --- | --- |
| archetype | `crates/engine/morf-kit` (Rust) | state, keys, pointer and gesture rules, signals, the slots a skin fills; no look, no Lua |
| widget / composite | `library/lib/kit` (Lua) | an archetype with settings (`widgets.lua`), or several wired together (`composites/`); layout only |
| skin | a theme (Lua) | every pixel: slots, tokens, transitions |

Rules:

1. **Names.** An Adw class is reachable by its name in snake_case, without
   the prefix: `AdwNavigationView` becomes `navigation_view` and
   `AdwToastOverlay` becomes `toast_overlay`. Where morf already has the
   thing under another name, the Adw name becomes the primary one and the
   old name stays as an alias. Archetype names (`Navigation`, `Shell`,
   `Popup`) stay as they are, since Adw names live at the widget level.
2. **API shape.** A property becomes a spec field, and also a state field
   when a skin must follow its changes. A signal becomes an `on_*` handler.
   A method becomes a call on the handle the constructor returns, so
   `adw_navigation_view_push_by_tag (view, "x")` becomes
   `view.push_by_tag("x")`. No GObject, no CSS engine, no `.ui` files.
3. **Logic in Rust.** Anything that makes a decision belongs to an
   archetype: a queue, a page stack, a collapse, a breakpoint, a snap
   point, which response is the default. A composite may lay parts out and
   forward events, but it holds no `morf.state` that a decision reads.
   Timers stay on the Lua side as they do today (`Press`'s `"repeat"`):
   the archetype asks for a timer, and the Lua timer answers with an event.
4. **Style classes are variants.** `.suggested-action`,
   `.destructive-action`, `.flat`, `.pill`, `.circular`, `.boxed-list`,
   `.card`, `.heading`, `.title-1`…`.title-4`, `.caption`, `.monospace`,
   `.numeric`, `.dimmed`, `.osd`, `.toolbar`, `.navigation-sidebar`,
   `.linked`, `.accent`, `.success`, `.warning` and `.error` map to widget
   variants or kit functions of the same name, in snake_case.
5. **Themeable means the contract.** Every new entry goes into
   `library/lib/kit/contract.lua` with an `adw` field naming its class.
   That way `lib.kit.check` holds every theme to it.
6. **Out of scope:**
   - deprecated classes and their enums: AboutWindow, Flap, Leaflet,
     LeafletPage, MessageDialog, PreferencesWindow, Squeezer, SqueezerPage,
     ViewSwitcherTitle, EnumListModel and EnumListItem;
   - GTK itself, since morf-kit's archetypes stand in for the GTK widgets
     Adw builds on;
   - CssClassBinding and `bind_property_to_css_class*`, since a reactive
     binding on a variant already does this;
   - pixel-identical output with GTK.

Effort: S ≈ days, M ≈ 1–3 weeks, L ≈ a month or more, for one engineer who
knows the tree. Risk is the risk of the change breaking morf or a shell.

---

## 1. Inventory and coverage gate

**Why.** "1:1" needs a count that can be checked, not an impression.

**Build.**

1. `library/lib/kit/adwaita.lua` holds one row per Adw class and enum:
   `{ class = "AdwNavigationView", since = "1.4", name = "navigation_view",
   archetype = "Navigation", status = "done" | "partial" | "missing",
   gaps = { ... } }`.
2. `lib.kit.check` gains an Adwaita report listing what is covered, what is
   partial (with each gap) and what is missing. A spec in `library/tests/`
   fails when a `done` row's name is missing from the contract or from the
   default skin.
3. Fill each row by reading the code, starting from the first reading
   below. Record `since` from the reference so that classes newer than the
   last stable release are visible.

**Proof.** The report runs in `oslo make test`, and its counts go into
§Progress.

### First reading

Read on 2026-10-27 from `contract.lua` (the libadwaita contract the
slimdown branch left: 12 archetypes, 13 display widgets, 28 composites),
the morf-kit sources and the composites. Step 1 confirms each row. "R"
means the logic is in Rust, "L" means it sits in a Lua composite.

**Windows and chrome**

| Adw | morf today | Gap |
| --- | --- | --- |
| Application, ApplicationWindow, Window | `lib.kit.app` `application` under `morf app`, `morf.window.toplevel` (L + host); Shell widget `application_window` (R) | breakpoints on the window (§5) |
| HeaderBar | Shell widget `header_bar` (L) | centering policy, start/end title buttons, decoration layout, back button tied to `can_pop` (§6) |
| WindowTitle | display `window_title` | none |
| ToolbarView | Shell widget `toolbar_view` (R) | ToolbarStyle (flat, raised, raised border), revealing the top and bottom bars, content extending to the edges |
| Bin | any `ui.Item` | alias only |

**Adaptive layout**

| Adw | morf today | Gap |
| --- | --- | --- |
| Breakpoint, BreakpointBin, BreakpointCondition | Shell `breakpoints`: ascending widths only (R); Shell widget `breakpoint_bin` | height and aspect-ratio conditions, `and`/`or`, px/pt/sp units, any container, setters applied and reverted (§5) |
| Clamp, ClampLayout, ClampScrollable | Shell widget `clamp` | maximum size and tightening threshold as a layout, scrollable form |
| MultiLayoutView, Layout, LayoutSlot | Shell widget `multi_layout_view` | layouts by name and slots (§5) |
| WrapBox, WrapLayout | flex wrap in morf-layout, Collection `flow_box` | child and line spacing, JustifyMode, WrapPolicy, natural line length |
| NavigationSplitView | Shell widget (R) | sidebar width fraction with min and max, `show_content`, collapsing into navigation pages (§6) |
| OverlaySplitView | Shell widget (R) | `pin_sidebar`, sidebar position, show and hide swipes (§4, §6) |

**Navigation**

| Adw | morf today | Gap |
| --- | --- | --- |
| NavigationView, NavigationPage | Navigation `navigation_view` (R) | pages with tag, title and `can_pop`; push and pop by tag, replace, pop on Escape, back swipe, `get_next_page` (§6) |
| ViewStack, ViewStackPage, ViewStackPages | Navigation `view_stack` (R) | page title, icon, badge number, `needs_attention`, `visible`, homogeneous sizing |
| ViewSwitcher, InlineViewSwitcher, ViewSwitcherBar | Selection widgets (R) | ViewSwitcherPolicy (narrow/wide), InlineViewSwitcherDisplayMode, revealing the bar on narrow |
| ViewSwitcherSidebar | missing | the sidebar form |
| Sidebar, SidebarItem, SidebarSection | `sidebar` composite (L: Selection + Disclosure) | SidebarMode; logic into Rust (§6) |
| Carousel, CarouselIndicatorDots, CarouselIndicatorLines | Navigation `carousel` (L state over R, Drag swipe); Selection `carousel_indicator_dots`, `carousel_indicator_lines` | fractional position, spacing, wheel, long swipes, reveal duration (§8) |
| TabView, TabPage, TabBar, TabButton, TabOverview | Navigation `tab_view` (L) with the `tab_bar` and `tab_overview` composites and Press `tab_button` | pinned pages, close confirmation, indicator/loading/attention, TabViewShortcuts, transfer between views (§9) |

**Rows and preferences**

| Adw | morf today | Gap |
| --- | --- | --- |
| PreferencesRow, ActionRow, SwitchRow, ComboRow, EntryRow, PasswordEntryRow, SpinRow, ExpanderRow, ButtonRow | the row composites by those names (L over Press, Range, TextField, Disclosure and Selection, R) | per-row property parity, EntryRow apply state, ExpanderRow enable switch (§11) |
| PreferencesGroup, PreferencesPage | `preferences_group`, `preferences_page` | header suffix, description, separate rows, page icon and name for a dialog's switcher |
| PreferencesDialog | `preferences_dialog` composite (L) | search over rows, subpages, toasts inside it (§10) |

**Dialogs and sheets**

| Adw | morf today | Gap |
| --- | --- | --- |
| Dialog | Popup `dialog` (R) | DialogPresentationMode (auto, floating, bottom sheet by size), `can_close` with `close_attempt`, content size, `follows_content_size` |
| AlertDialog | Popup `alert_dialog` | responses (id, label, ResponseAppearance, enabled), default and close response, `choose` with a callback, extra child |
| AboutDialog | `about_dialog` composite (L) | release notes, credit and legal sections, troubleshooting, `show_about_dialog`, AppStream input |
| ShortcutsDialog, ShortcutsSection, ShortcutsItem, ShortcutLabel | `shortcuts_dialog` composite (L), display `shortcut_label` | the section and item names |
| BottomSheet | Popup `bottom_sheet`, modal only | a non-modal sheet with a bottom bar and drag handle, opening and closing by swipe, full width, align |

**Feedback**

| Adw | morf today | Gap |
| --- | --- | --- |
| Toast, ToastOverlay | `toast_overlay` composite (L: timeouts, actions) | queue in Rust with ToastPriority, one toast shown at a time, timeout 0 meaning until dismissed, `dismissed` and `button_clicked` (§7) |
| Banner | `banner` composite (Disclosure + Press) | BannerButtonStyle |
| StatusPage | display `status_page` | none |
| Spinner, SpinnerPaintable | display `spinner` | the paintable form (a spinner as an image) |
| Avatar | display `avatar` with initials | colour from the text, custom image, rendering to an image |

**Buttons**

| Adw | morf today | Gap |
| --- | --- | --- |
| ButtonContent | display `button_content` | `can_shrink`, `use_underline` |
| SplitButton | `split_button` composite (L) | its focus and keys in Rust (§12) |
| Toggle, ToggleGroup | Selection `toggle_group` (R) | active by name, homogeneous, `can_shrink`, a Toggle's icon, label and tooltip |

**Style and motion**

| Adw | morf today | Gap |
| --- | --- | --- |
| StyleManager, ColorScheme, AccentColor | portal preferences in `morf-system/src/prefers.rs` (color scheme, contrast, reduced motion, accent colour); `skin.use`; the default kit's `light`, `dark` and `high_contrast` | one owner with an app override of the scheme, accent as a named colour (§3) |
| Animation, TimedAnimation, SpringAnimation, SpringParams, Easing, AnimationTarget family | `morf.animation` tweens and springs (morf-scene, animato); the contract's motion tokens | Adw parameter names on `morf.animation`, following reduced motion (§4) |
| SwipeTracker, Swipeable | Drag `swipe`, scroll fling | one tracker with snap points, overshoot, long swipes and mouse drag, shared by navigation, split views, carousel and sheets (§4) |
| LengthUnit, lerp, rgba_to_standalone | morf-value density, Color and HCT | sp units in breakpoints, standalone accent |

---

## 2. Names and aliases

**Why.** The slimdown branch named the contract after libadwaita, so only a
few rows still lack just the name.

**Build.** For each one, add a contract entry with `adw`, and a
default-skin entry that falls back to the existing look:

- `shortcuts_section`, `shortcuts_item`, over `shortcuts_dialog`'s groups;
- `view_switcher_sidebar`.

**Proof.** Those rows turn `done`, and one spec builds each widget by its
Adw name.

## 3. Style manager

**Where.** `morf-kit/src/style.rs` decides; `morf-system/src/prefers.rs`
already reads the portal. The Lua side gets `lib.kit.style`.

**Build.**

1. **ColorScheme:** `default`, `force_light`, `prefer_light`,
   `prefer_dark`, `force_dark`. The system preference and the
   configuration's override resolve to `dark`, as AdwStyleManager does.
   Contrast resolves to `high_contrast`.
2. **AccentColor:** the nine named accents (blue, teal, green, yellow,
   orange, red, pink, purple, slate) with libadwaita's values, plus the
   standalone form for text on a plain background.
3. **Skins:** they read `style.dark()`, `style.high_contrast()` and
   `style.accent()` instead of flags of their own. A shell that keeps its
   own appearance setting (eva's `EVA_APPEARANCE`) sets the override.

**Proof.**
- morf-kit tests cover the resolution table.
- A spec on a private bus changes the fake portal's scheme and watches a
  skin rebuild.

## 4. Motion and the swipe tracker

**Why.** NavigationView, the split views, Carousel, BottomSheet and
TabOverview all ride one swipe model in libadwaita. Building it once, before
them, keeps their behaviour consistent.

**Where.** Animations already live in morf-scene and morf-runtime. The new
swipe tracker goes in `morf-kit/src/swipe.rs`, a state machine fed pointer,
touch and scroll events.

**Build.**

1. **Animation names:**
   - TimedAnimation: value from and to, duration, easing, repeat count,
     reverse, alternate.
   - SpringAnimation: damping ratio, mass, stiffness, epsilon, clamp,
     initial velocity, estimated duration.
   - Shared: play, pause, resume, reset, skip; AnimationState and `done`.
   - Map the parameters onto `morf.animation` and add the missing parts.
2. **Easing:** every libadwaita easing, by its Adw name.
3. **Reduced motion:** when it is on, an animation skips to its end, which
   is what `get_enable_animations` reports.
4. **SwipeTracker:**
   - Settings: snap points, distance, progress, orientation, `reversed`,
     `allow_mouse_drag`, `allow_long_swipes`, lower and upper overshoot.
   - Phases: begin, prepare, update, and end with a velocity, which picks
     the target snap point.

**Proof.**
- Rust tests pick the right snap point from a velocity.
- A spec swipes a stack back on the default skin.

## 5. Adaptive layout

**Where.**
- A new archetype in `morf-kit/src/breakpoint.rs` for breakpoints.
- Shell's width-only `breakpoints` rebuilt on top of it.
- Clamp and WrapBox as morf-layout behaviours, since they are layout and
  layout is already Rust.

**Build.**

1. **Conditions:** parsed in Adw's syntax (`max-width: 400sp`,
   `min-aspect-ratio: 4/3`, `and`, `or`, parentheses). Given the
   container's size and the text scale, the archetype answers which
   breakpoint applies; the last match wins, as in Adw.
2. **`breakpoint_bin`, and breakpoints on a window:** Lua passes
   `{ condition, set = { ... }, on_apply, on_unapply }`. Rust picks the
   breakpoint, and Lua applies and reverts the setters, which are bindings.
3. **`multi_layout_view` with `layout_slot`:** the active layout is
   selected by breakpoint, and slot children move between layouts through
   `ui.reparent`.
4. **Clamp:** maximum size and tightening threshold, plus the scrollable
   form.
5. **WrapBox:** child and line spacing, JustifyMode, WrapPolicy, natural
   line length.

**Proof.**
- Rust tests cover condition parsing and match order.
- A spec resizes a surface across breakpoints and checks what applies.
- Shell's existing specs pass unchanged.

## 6. Navigation

**Where.** `navigation.rs` (the stack mode gains page records), `shell.rs`
(the split views), and a Rust home for Sidebar.

**Build.**

1. **NavigationView:**
   - Pages are `{ tag, title, can_pop }`.
   - Calls: `push`, `push_by_tag`, `pop`, `pop_to_tag`, `pop_to_page`,
     `replace`, `replace_with_tags`, `find_page`, `visible_page`,
     `previous_page`.
   - Signals: `pushed`, `popped`, `replaced`, `get_next_page`.
   - Popping: on Escape, on Alt+Left and the back mouse button, and with
     the back swipe from §4.
   - `header_bar`'s back button reads `can_pop`.
2. **NavigationSplitView:** sidebar width fraction with min and max, and
   `show_content`. When collapsed it behaves as a two-page NavigationView.
3. **OverlaySplitView:** `collapsed`, `show_sidebar`, `pin_sidebar`,
   sidebar position start or end, width fraction, and the show and hide
   gestures.
4. **ViewStack:** page metadata. ViewSwitcher gets its policy and
   ViewSwitcherBar its revealing. ViewSwitcherSidebar is added.
5. **Sidebar:** SidebarMode, with items and sections as Rust state. The
   `sidebar` composite becomes layout only.

**Proof.**
- Archetype tests for each.
- Specs push, pop and swipe, and collapse both split views across a
  breakpoint.

## 7. Toasts and banners

**Where.** A new archetype in `morf-kit/src/toasts.rs`. The toast mode of
`notification_stack` becomes `toast_overlay` over it. Notification mode
stays as it is.

**Build.**

1. **Queue:** libadwaita's rules. One toast shows at a time. A normal
   toast waits its turn. A high-priority toast shows at once and sends the
   shown one back to the head of the queue.
2. **Toast:** title or custom title, button label, action, timeout in
   seconds (0 means until dismissed), priority, markup; `dismiss`,
   `dismiss_all`; `dismissed` and `button_clicked`. Pausing follows what
   `adw-toast-overlay.c` does.
3. **Banner:** `revealed` through Disclosure, a button label, and
   BannerButtonStyle.

**Proof.**
- Rust tests cover queue order under both priorities.
- A spec shows, queues and dismisses toasts with virtual time.

## 8. Carousel

**Where.** Navigation's carousel mode, or an archetype of its own if the
stack mode would be stretched too far.

**Build.**
- A fractional position for skins and indicators to read.
- Settings: `spacing`, `interactive`, `allow_mouse_drag`,
  `allow_long_swipes`, `allow_scroll_wheel`, `reveal_duration`, and spring
  scroll parameters (§4).
- `page_changed` and `scroll_to(page, animate)`.
- `carousel_indicator_lines` alongside the dots.
- The composite loses its `morf.state`.

**Proof.**
- Rust tests cover position and snapping.
- The existing carousel spec passes, and a new one swipes and wheels.

## 9. Tabs

**Where.** A new archetype in `morf-kit/src/tabs.rs` holds the page model.
TabBar, TabOverview and TabButton are skins and composites over it, using
Drag reorder and the Collection grid.

**Build.**

1. **Pages:** title, tooltip, icon, indicator icon (activatable or not),
   loading, `needs_attention`, pinned, keyword.
2. **The view:**
   - `selected`, `n_pages`, `n_pinned_pages`. Pinned pages come first, and
     a reorder stays within its part.
   - Inserting, pinning and reordering.
   - Closing through the `close_page` signal and `close_page_finish`
     (confirm or keep), plus closing the others or those before or after.
3. **Transfer:** pages move between views through Drag's transfer mode;
   `create_window` asks for a new one.
4. **Shortcuts:** per the TabViewShortcuts bitfield.
5. **TabBar:** autohide, expand tabs, inverted, start and end actions.
6. **TabOverview:** open, search, a new-tab button.
7. **TabButton:** page count and attention.

**Proof.**
- Rust tests cover pinned ordering, close confirmation and shortcuts.
- The existing `tab_view` specs pass on the new model.

## 10. Dialogs and sheets

**Where.** `popup.rs` gains presentation modes, and alert-dialog responses
get a home of their own in morf-kit.

**Build.**

1. **Dialog:**
   - Presentation is `auto`, `floating` or `bottom_sheet`. `auto` switches
     at the sizes `adw-dialog.c` uses and follows §5's breakpoints.
   - `can_close` with `close_attempt`, content width and height,
     `follows_content_size`.
2. **AlertDialog:**
   - Responses carry id, label, appearance (default, suggested,
     destructive) and enabled.
   - A default response and a close response, heading and body, and an
     extra child.
   - `choose(callback)`.
3. **PreferencesDialog:** search across rows, `push_subpage` and
   `pop_subpage` (on §6), and toasts (on §7).
4. **AboutDialog:** the full field set, plus `show_about_dialog`. Reading
   AppStream data is an open question.
5. **BottomSheet:** the persistent kind, with `open`, `modal`, a drag
   handle, `can_open` and `can_close` by swipe (§4), a bottom bar that
   reveals, full width and align.

**Proof.**
- Rust tests cover response rules and presentation choice.
- Specs open each dialog at a wide and a narrow size.

## 11. Rows

**Where.** Mostly Lua layout in `rows.lua`, over archetypes that already
exist. Rust changes in two places only:
- TextField gains EntryRow's apply state: `show_apply_button`, and `apply`
  fires when the text differs from the last value applied.
- Disclosure gains ExpanderRow's `enable_expansion` and its switch.

**Build.** Property parity per row:

| Row | Properties |
| --- | --- |
| ActionRow | subtitle, title and subtitle line limits, selectable subtitle, activatable widget, prefix and suffix |
| ComboRow | model, selected, `use_subtitle`, `enable_search`, a label function in place of the GTK expression |
| SpinRow | climb rate, digits, numeric, snap to ticks, update policy, wrap |
| SwitchRow | `active` |
| ButtonRow | start and end icons |
| ExpanderRow | subtitle lines, `show_enable_switch`, prefix, suffix, child rows |
| PreferencesGroup | header suffix, description, separate rows |

**Proof.** A spec per row against the default skin, checking each property
and signal.

## 12. Buttons

**Build.**
1. **SplitButton:** two presses sharing focus and keys, opening a menu
   Popup; `clicked`, dropdown tooltip, direction.
2. **ButtonContent:** `can_shrink`, `use_underline`.
3. **ToggleGroup:** parity with Adw's (active by name or index,
   homogeneous, `can_shrink`, each Toggle's icon, label and tooltip).

**Proof.** Rust tests for SplitButton's keys, and one spec per widget.

## 13. The adwaita skin

**Where.** `library/lib/kit/skins/adwaita`, extending `default`. A gallery
app in `examples/apps/adwaita` mirrors the pages of the Adwaita Demo
(`adwaita-1-demo`).

**Build.**
- **Tokens from libadwaita's stylesheet sources:**
  - colours for light, dark and high contrast;
  - the accent from §3;
  - radii and spacing;
  - the type scale (`title_1`…`title_4`, `heading`, `body`, `caption`);
  - control heights.
- **Skins:** one for every contract entry that has an `adw` field.
- **Timing:** it grows alongside the items above, starting after §3.

**Proof.**
- `morf render` draws each gallery page in light, dark and high contrast
  into snapshot specs.
- A side-by-side check by eye against the Adwaita Demo. Differences are
  written down here, not chased pixel by pixel.

**Differences seen.** `examples/apps/adwaita/tests/gallery_spec.lua`
draws the 18 pages in each of the three schemes. Compared by eye against
the Adwaita Demo, these differences remain:
- Scrollbars are always drawn as a thin line. GTK's overlay scrollbars
  show only while the pointer moves over the page or it scrolls.
- The `sidebar` composite keeps the kit's look: the chosen item's icon
  takes the accent, and the other labels are dimmed. AdwSidebar draws
  both in the ink and marks the chosen row by its ground alone.
- A card that holds a split view shows square corners, because the
  view's grounds are drawn over the card's rounding. GTK clips the view
  to the card.
- The gallery's pages are this kit's widgets laid out after the demo's
  pages, not ports of its UI files. Spacing inside a page comes from
  morf's layout, not GtkBox's.

## 14. Themes downstream

The contract's `M.stage` makes every kit implement each entry at or below
it. New entries land at stage 23 or later, one stage per item.

`M.stage` rises only when all four kits pass `lib.kit.check`: `default`,
`adwaita`, and eva's material and tsugumori. eva tracks its share of the
work in its own repository.

**Stage 23.** `M.stage` is 23. All four kits pass `lib.kit.check` at
it: `default` and `adwaita` in this repository, and eva's material and
tsugumori on eva's branch `kit-contract`. That branch's
`themes/kit/contract.lua` maps the wallpaper's Material scheme onto the
contract's tokens and draws the display widgets with morf's default
display skins. It uses nothing that morf v0.6.6's library lacks, so the
branch works with the v0.6.6 eva pins and needs no newer morf release.

Stage 23's four entries ask nothing more of a kit:
- `view_switcher_sidebar` is drawn by the Selection skin every kit has;
- `preferences_row`, `shortcuts_item` and `shortcuts_section` are
  composites, which need only the library's own modules.

`kit_adwaita_spec` holds that here, and eva's `tests/kit_contract_spec.lua`
checks both of its themes at the library's stage, and that their colours
follow a new scheme. eva's suite gains no failure from the branch on
develop's library or on v0.6.6's.

## Sequencing and dependencies

| # | Item | Effort | Risk | Needs |
| - | --- | --- | --- | --- |
| 1 | Inventory and coverage gate | S | Low | — |
| 2 | Names and aliases | S | Low | 1 |
| 3 | Style manager | S–M | Low | 1 |
| 4 | Motion and the swipe tracker | M | Medium | 1 |
| 5 | Adaptive layout | M | Medium | 1 |
| 6 | Navigation | M–L | Medium | 4, 5 |
| 7 | Toasts and banners | S–M | Low | 1 |
| 8 | Carousel | S–M | Low | 4 |
| 9 | Tabs | M–L | Medium | 4 |
| 10 | Dialogs and sheets | M | Medium | 4, 5, 6, 7 |
| 11 | Rows | S–M | Low | 2 |
| 12 | Buttons | S | Low | 2 |
| 13 | The adwaita skin | L | Low | 3, then grows with each |
| 14 | Themes downstream | ongoing | Low | each stage |

Items 7, 11 and 12 depend on nothing but the inventory and can run in
parallel with 4–6.

## Open questions

1. **Target version.** Gate on the last stable libadwaita and track
   main's additions as `since` rows, or gate on main? Taken as the
   second: the inventory reads main (`M.reference`, 1.11.alpha), and
   every row carries the `since` of its release.
2. **Clashing names.** morf's `Sheet` archetype is a spreadsheet grid,
   while Adw's BottomSheet is a sheet. The `sidebar` composite predates
   AdwSidebar. The proposal is to keep the archetype names and use Adw
   names for widgets only. Taken as proposed: AdwBottomSheet is the
   `bottom_sheet` widget on the Popup archetype, AdwSidebar the
   `sidebar` widget on `sidebar.rs`, and no `Sheet` archetype is left
   to clash.
3. **AboutDialog from AppStream.** Parse AppStream XML in Rust
   (morf-system), or leave `from_appdata` out? Taken as the first:
   morf-system's `appstream.rs` parses it (`roxmltree`, already in the
   lock file) and picks translations by the locale, and Lua reads it as
   `morf.apps.appstream`.
4. **eva's settings pages.** Should eva's settings pages
   (`lib.util.settings_pages`) move onto NavigationView once §6 lands?
   They have: eva's `lib/shell/settings/pages.lua` keeps its route tree
   on morf-kit's Navigation archetype in stack mode, so Back, Alt+Left
   and the back button each pop one level.

## Progress

| § | Landed | Adwaita report after it |
| - | --- | --- |
| 1 | `lib.kit.adwaita` (108 rows, 27 out of scope), `check.adwaita`, `M.stage` and `contract.due`, `oslo make lua-test` | 5 done, 60 partial, 43 missing |
| 2 | `shortcuts_section`, `shortcuts_item` and `view_switcher_sidebar` at stage 23, `widgets.bin`, Adw `sections` on the shortcuts dialog | 9 done, 60 partial, 39 missing |
| 3 | `morf-kit/src/style.rs` (schemes, nine accents, nearest accent, Oklab standalone), `lib.kit.style`, the default kit following it, `test.prefer` | 14 done, 57 partial, 37 missing |
| 4 | `morf-kit/src/swipe.rs` (the SwipeTracker archetype: snap points, overshoot, long swipes, Adw's fling projection), `motion.rs` (35 Adw easings, the damped spring and its duration), `lib.kit.animation`, `lib.kit.swipe`, the navigation view's back swipe | 27 done, 51 partial, 30 missing |
| 5 | `morf-kit/src/breakpoint.rs` (Adw conditions, the Breakpoint archetype, Shell's breakpoints on it), `flow.rs` (the clamp's eased size and the wrap box's lines, for `ui.Layout`), `lib.kit.archetypes.adaptive` (setters on bins and windows, clamp, clamp_scrollable, wrap_box, multi_layout_view with layouts and slots) | 47 done, 40 partial, 21 missing |
| 6 | `navigation.rs` page records (tag, title, can_pop, visible), back, pop_to, replace, get_next_page, Escape; the header bar's back button, centering policy and decoration layout; view stack metadata, `stack_pages`, switcher policy, badges, display mode and bar reveal; `shell.rs` split views (fraction, pages, pin, position, swipes); `sidebar.rs` (SidebarMode, walk across sections) | 65 done, 31 partial, 12 missing |
| 7 | `toasts.rs` queue (one at a time, high priority to the head, timeout held while hovered), `toast_overlay` on it with toast records, `dismiss_all`, the button; BannerButtonStyle; the notification stack's toast mode is the overlay | 70 done, 29 partial, 9 missing |
| 8 | `carousel.rs` (fractional position, scroll_to, wheel step and pause, insert, remove and reorder keeping the shown page, keys by orientation and direction); `archetypes/carousel.lua` on it with a spring and lib.kit.swipe; indicators following the position; clamped spring durations as libadwaita's | 74 done, 25 partial, 9 missing |
| 9 | `tabs.rs` (pinned part, reorder within it, close_page and close_finish, close other, before and after, parent selection, detach, TabViewShortcuts); `archetypes/tabs.lua` (page records, transfer_page, create_window); tab bar pinned strip, autohide, expand_tabs, inverted, start and end widgets, indicators; overview search and new tab; tab button attention. Dragging a tab between bars is left | 79 done, 22 partial, 7 missing |
| 10 | `popup.rs` presentation (auto picks a bottom sheet at 450 by 360 sp, as `adw-dialog.c`), `can_close` with `close_attempt`; `alert.rs` responses (appearance, enabled, default and close response, Return and Escape); `archetypes/dialog.lua`: alert dialog with `choose` and an extra child, the persistent bottom sheet (modal scrim, drag handle, bottom bar, swipes, can_open and can_close), `show_about_dialog` and `show_about_dialog_from_appdata` (metainfo read by pattern in Lua, open question 3); preferences dialog search, subpages and toasts; about dialog with Adw's full field set and its What's New and Troubleshooting pages | 88 done, 17 partial, 3 missing |
| 11 | The row frame (prefixes and suffixes, title and subtitle line limits, markup, a selectable subtitle, title and subtitle setters) and `preferences_row` on it; action row's activatable widget; combo row's `use_subtitle`, `enable_search` and label function; `range.rs` climb rate, `numeric`, `update_policy` and typed values, the spin button's value editable and its steppers repeating; `text_field.rs` apply state and the entry row's apply button, input purpose, prefixes and suffixes; `disclosure.rs` `enable_expansion` and the expander row's switch, prefixes, suffixes and `add_row`; separate rows in a preferences group | 98 done, 8 partial, 2 missing |
| 12 | `split.rs` (SplitButton: Left and Right between the halves, mirrored; Alt+Down and the arrow's direction open the menu; Escape shuts it; direction sets the arrow and placement) and the split button on it with tooltips; button content `use_underline` (`press.mnemonic`) and `can_shrink`; toggle group by name (`toggles`, `active_name`, `on_active_changed`), `homogeneous`, `can_shrink`, icon with label, tooltips, disabled toggles, `widgets.toggle`; tooltips hide on a press or another popup until the pointer leaves | 102 done, 5 partial, 1 missing |
| 13 | `lib.kit.skins.adwaita`: libadwaita 1.10's palettes with translucent inks, Oklab standalone tones, radii, type scale and heights, and `blend = "srgb"`. The default kit gained `tokens`, `extend` and `draw.fade`. Also in this item: the avatar's colour classes, initials and custom image; `spinner_paintable` and a `paintable` on image and status page; a button's `use_underline` and `child`; and the toolbar view's bar styles, reveals and content extension (`bars.rs`). The gallery app in `examples/apps/adwaita` has snapshot specs in light, dark and high contrast. Fixed on the way: switches and check buttons were drawn as plain buttons; entry text did not follow the palette; rows of a preferences group overlapped; the settings drawer was broken; untitled sidebar sections had headers. Then the part of §9 that was left: a tab dragged off its bar carries a token (`tabs.carry`, `tabs.MIME`) to the bar it is dropped on, or asks `create_window` for a new one. Last, open question 3: the metainfo is parsed in Rust (`morf.apps.appstream`), translations included | 108 done, 0 partial, 0 missing |
| 14 | `M.stage` is 23, because eva's branch `kit-contract` gives material and tsugumori `kit.tokens` and the 13 display skins, so all four kits pass the contract, and stage 23 asks nothing more of them. Then the tab drag, run live under headless sway (`tools/sandbox/tabdrag.steps`, with a held pointer button in `vpointer.py`): a tab lands on another bar, or asks for a window. Fixed on the way: a press now ends when the compositor takes the pointer, a reorder drag passes every tab it crosses, reading a node inside a `ui.Layout` function no longer panics, the default kit's osd ground stays dark in a light scheme, and a window title centres in its width. Last, the five functions out of scope without a reason in rule 6: `adw_init` and `adw_is_initialized` are `lib.kit.app.init` and `is_initialized`, and `adw_get_major_version`, `minor` and `micro` are `lib.kit.adwaita`'s, read from the release the inventory follows. The 22 left out are rule 6's | 113 done, 0 partial, 0 missing |
