//! `morf.window.menu`, `morf.apps.entries`, `morf.apps.appstream` and
//! `morf.paths.session`: menu models, the applications a launcher lists and
//! an application's metainfo, over `morf_system`'s.

use luna::{Callback, CallbackReturn, Context, Table, UserData, UserRef, Value as LuaValue};
use morf_system::desktop_entries::{DesktopEntries, desktop_paths, session_paths};
use std::cell::RefCell;
use std::collections::HashMap;
use std::path::PathBuf;

use morf_system::menu::Menu;

use crate::{
    api::ui::scene::*, runtime::state::*, value::lua::*, value::table::*, vm::execute::*,
    vm::permissions::gated, vm::types::*,
};

pub(crate) fn install_menu_desktop_api<'gc>(
    ctx: Context<'gc>,
    state: std::rc::Rc<StateCell<ReactiveState>>,
    morf: Table<'gc>,
    limits: Limits,
) {
    let menu_entries = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let menu: UserRef<MenuToken> = stack.consume(ctx)?;
        stack.replace(ctx, menu_entries_to_lua(ctx, menu.menu.borrow().entries()));
        Ok(CallbackReturn::Return)
    });
    let menu_children = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (menu, parent): (UserRef<MenuToken>, LuaValue) = stack.consume(ctx)?;
        let parent = match parent {
            LuaValue::Nil => None,
            LuaValue::String(value) => Some(value.display_lossy().to_string()),
            _ => return Err(HostError("menu parent must be a string or nil".into()).into()),
        };
        let menu = menu.menu.borrow();
        let children = menu
            .children(parent.as_deref())
            .map_err(|error| HostError(error.to_string()))?;
        stack.replace(ctx, menu_entries_to_lua(ctx, children));
        Ok(CallbackReturn::Return)
    });
    let menu_entry = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (menu, id): (UserRef<MenuToken>, String) = stack.consume(ctx)?;
        match menu.menu.borrow().entry(&id) {
            Some(entry) => stack.replace(ctx, menu_entry_to_lua(ctx, entry)),
            None => stack.replace(ctx, LuaValue::Nil),
        }
        Ok(CallbackReturn::Return)
    });
    let menu_activate = Callback::from_fn(&ctx, {
        move |ctx, _, mut stack| {
            let (menu, id): (UserRef<MenuToken>, String) = stack.consume(ctx)?;
            let activation = menu
                .menu
                .borrow_mut()
                .activate(&id)
                .map_err(|error| HostError(error.to_string()))?;
            let callback = menu.callbacks.get(&id).cloned();
            if let Some(callback) = callback {
                execute_handler_args(ctx, &callback, &[], limits).map_err(HostError)?;
            }
            let value = Table::new(&ctx);
            value.set_field(ctx, "id", activation.id.as_str());
            value.set_field(ctx, "check_state", check_state_name(activation.check_state));
            stack.replace(ctx, value);
            Ok(CallbackReturn::Return)
        }
    });
    let menu_set_enabled = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (menu, id, enabled): (UserRef<MenuToken>, String, bool) = stack.consume(ctx)?;
        menu.menu
            .borrow_mut()
            .set_enabled(&id, enabled)
            .map_err(|error| HostError(error.to_string()))?;
        Ok(CallbackReturn::Return)
    });
    let menu_set_visible = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (menu, id, visible): (UserRef<MenuToken>, String, bool) = stack.consume(ctx)?;
        menu.menu
            .borrow_mut()
            .set_visible(&id, visible)
            .map_err(|error| HostError(error.to_string()))?;
        Ok(CallbackReturn::Return)
    });
    let menu_set_checked = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (menu, id, checked): (UserRef<MenuToken>, String, LuaValue) = stack.consume(ctx)?;
        let checked = parse_check_state(checked).map_err(HostError)?;
        menu.menu
            .borrow_mut()
            .set_check_state(&id, checked)
            .map_err(|error| HostError(error.to_string()))?;
        Ok(CallbackReturn::Return)
    });
    let menu_methods = Table::new(&ctx);
    menu_methods.set_field(ctx, "entries", menu_entries);
    menu_methods.set_field(ctx, "children", menu_children);
    menu_methods.set_field(ctx, "entry", menu_entry);
    menu_methods.set_field(ctx, "activate", menu_activate);
    menu_methods.set_field(ctx, "set_enabled", menu_set_enabled);
    menu_methods.set_field(ctx, "set_visible", menu_set_visible);
    menu_methods.set_field(ctx, "set_checked", menu_set_checked);
    let menu_metatable = Table::new(&ctx);
    menu_metatable.set_field(ctx, "__index", menu_methods);
    let menu_metatable = ctx.stash(menu_metatable);
    let menu = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let options: Table = stack.consume(ctx)?;
        let entries = match options.get_value(ctx, "entries") {
            LuaValue::Nil => options,
            LuaValue::Table(entries) => entries,
            _ => return Err(HostError("menu entries must be a table".into()).into()),
        };
        let mut callbacks = HashMap::new();
        let entries = parse_menu_entries(ctx, entries, 0, &mut callbacks).map_err(HostError)?;
        let menu = Menu::new(entries).map_err(|error| HostError(error.to_string()))?;
        let userdata = UserData::new_static(
            &ctx,
            MenuToken {
                menu: RefCell::new(menu),
                callbacks,
            },
        );
        userdata.set_metatable(ctx, Some(ctx.fetch(&menu_metatable)));
        stack.replace(ctx, userdata);
        Ok(CallbackReturn::Return)
    });
    crate::api::namespace::table(ctx, morf, "window").set_field(ctx, "menu", menu);

    let desktop_applications = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let entries: UserRef<DesktopEntriesToken> = stack.consume(ctx)?;
        let values = Table::new(&ctx);
        for (index, entry) in entries.entries.borrow().applications().iter().enumerate() {
            values.set(ctx, index as i64 + 1, desktop_entry_table(ctx, entry))?;
        }
        stack.replace(ctx, values);
        Ok(CallbackReturn::Return)
    });
    let desktop_by_id = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (entries, id): (UserRef<DesktopEntriesToken>, String) = stack.consume(ctx)?;
        match entries.entries.borrow().by_id(&id) {
            Some(entry) => stack.replace(ctx, desktop_entry_table(ctx, entry)),
            None => stack.replace(ctx, LuaValue::Nil),
        }
        Ok(CallbackReturn::Return)
    });
    let desktop_lookup = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (entries, query): (UserRef<DesktopEntriesToken>, String) = stack.consume(ctx)?;
        match entries.entries.borrow().heuristic_lookup(&query) {
            Some(entry) => stack.replace(ctx, desktop_entry_table(ctx, entry)),
            None => stack.replace(ctx, LuaValue::Nil),
        }
        Ok(CallbackReturn::Return)
    });
    let desktop_launch = gated(
        ctx,
        &state,
        "run",
        "desktop_entries:launch",
        |ctx, _, mut stack| {
            let (entries, id): (UserRef<DesktopEntriesToken>, String) = stack.consume(ctx)?;
            entries
                .entries
                .borrow()
                .launch(&id, None)
                .map_err(HostError)?;
            Ok(CallbackReturn::Return)
        },
    );
    let desktop_launch_action = gated(
        ctx,
        &state,
        "run",
        "desktop_entries:launch_action",
        |ctx, _, mut stack| {
            let (entries, id, action): (UserRef<DesktopEntriesToken>, String, String) =
                stack.consume(ctx)?;
            entries
                .entries
                .borrow()
                .launch(&id, Some(&action))
                .map_err(HostError)?;
            Ok(CallbackReturn::Return)
        },
    );
    let desktop_methods = Table::new(&ctx);
    desktop_methods.set_field(ctx, "applications", desktop_applications);
    desktop_methods.set_field(ctx, "by_id", desktop_by_id);
    desktop_methods.set_field(ctx, "heuristic_lookup", desktop_lookup);
    desktop_methods.set_field(ctx, "launch", desktop_launch);
    desktop_methods.set_field(ctx, "launch_action", desktop_launch_action);
    let desktop_refresh = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let entries: UserRef<DesktopEntriesToken> = stack.consume(ctx)?;
        let changed = entries
            .entries
            .borrow_mut()
            .rescan(entries.paths.clone())
            .map_err(|error| HostError(error.to_string()))?;
        stack.replace(ctx, changed);
        Ok(CallbackReturn::Return)
    });
    desktop_methods.set_field(ctx, "refresh", desktop_refresh);
    let desktop_metatable = Table::new(&ctx);
    desktop_metatable.set_field(ctx, "__index", desktop_methods);
    let desktop_metatable = ctx.stash(desktop_metatable);
    let desktop_entries = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let paths: LuaValue = stack.consume(ctx)?;
        let paths = match paths {
            LuaValue::Nil => desktop_paths(),
            LuaValue::Table(paths) => table_string_array(ctx, paths, 256)
                .map_err(HostError)?
                .into_iter()
                .map(PathBuf::from)
                .collect::<Vec<_>>(),
            _ => {
                return Err(HostError("desktop_entries paths must be a table".into()).into());
            }
        };
        let entries = DesktopEntries::scan_paths(paths.clone())
            .map_err(|error| HostError(error.to_string()))?;
        let userdata = UserData::new_static(
            &ctx,
            DesktopEntriesToken {
                entries: RefCell::new(entries),
                paths,
            },
        );
        userdata.set_metatable(ctx, Some(ctx.fetch(&desktop_metatable)));
        stack.replace(ctx, userdata);
        Ok(CallbackReturn::Return)
    });
    crate::api::namespace::table(ctx, morf, "apps").set_field(ctx, "entries", desktop_entries);

    let appstream = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (xml, languages): (luna::String, LuaValue) = stack.consume(ctx)?;
        let languages = match languages {
            LuaValue::Nil => morf_system::appstream::locale_languages(),
            LuaValue::Table(list) => table_string_array(ctx, list, 64).map_err(HostError)?,
            _ => return Err(HostError("appstream languages must be a list".into()).into()),
        };
        let xml = xml.display_lossy().to_string();
        match morf_system::appstream::parse(&xml, &languages) {
            Ok(component) => stack.replace(ctx, appstream_table(ctx, &component)),
            Err(error) => stack.replace(ctx, (LuaValue::Nil, error)),
        }
        Ok(CallbackReturn::Return)
    });
    crate::api::namespace::table(ctx, morf, "apps").set_field(ctx, "appstream", appstream);

    // Where the sessions a greeter can start are described. Handed over as
    // paths rather than as a second kind of entry list, because they are
    // ordinary desktop entries in two other directories — so this composes with
    // the constructor above rather than duplicating it:
    //
    //     local sessions = morf.apps.entries(morf.paths.session())
    //
    // A configuration that wants both asks for both and concatenates. The
    // engine does not need an opinion about that.
    let session_paths_fn = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let paths = Table::new(&ctx);
        for (index, path) in session_paths().into_iter().enumerate() {
            paths
                .set(
                    ctx,
                    index as i64 + 1,
                    LuaValue::String(ctx.intern(path.to_string_lossy().as_bytes())),
                )
                .expect("session path table accepts integer keys");
        }
        stack.replace(ctx, paths);
        Ok(CallbackReturn::Return)
    });
    crate::api::namespace::table(ctx, morf, "paths").set_field(ctx, "session", session_paths_fn);
}

/// A component as Lua sees it: its fields as strings, `urls` keyed by type,
/// `releases` a list of `{ version, date, description }`, newest first.
fn appstream_table<'gc>(
    ctx: Context<'gc>,
    component: &morf_system::appstream::Component,
) -> Table<'gc> {
    let text = |value: &Option<String>| {
        value.as_deref().map_or(LuaValue::Nil, |s| {
            LuaValue::String(ctx.intern(s.as_bytes()))
        })
    };
    let out = Table::new(&ctx);
    out.set_field(ctx, "id", text(&component.id));
    out.set_field(ctx, "name", text(&component.name));
    out.set_field(ctx, "summary", text(&component.summary));
    out.set_field(ctx, "developer_name", text(&component.developer_name));
    out.set_field(ctx, "project_license", text(&component.project_license));
    let urls = Table::new(&ctx);
    for (kind, address) in &component.urls {
        urls.set(
            ctx,
            ctx.intern(kind.as_bytes()),
            ctx.intern(address.as_bytes()),
        )
        .expect("a url table takes string keys");
    }
    out.set_field(ctx, "urls", urls);
    let releases = Table::new(&ctx);
    for (index, release) in component.releases.iter().enumerate() {
        let entry = Table::new(&ctx);
        entry.set_field(ctx, "version", ctx.intern(release.version.as_bytes()));
        entry.set_field(ctx, "date", text(&release.date));
        entry.set_field(ctx, "description", text(&release.description));
        releases
            .set(ctx, index as i64 + 1, entry)
            .expect("a release list takes integer keys");
    }
    out.set_field(ctx, "releases", releases);
    out
}
