//! `ui.sdf_shape(name, { lua, params })`: a shape written as a Lua function
//! and registered by name, which an `SdfShape` layer then names in `shape`;
//! or `{ wgsl, params, cpu }`, the same in WGSL with its Lua twin. Also the
//! input regions that sample either on the CPU.

use luna::{Callback, CallbackReturn, Closure, Context, Function, Table, Value as LuaValue};
use morf_shader::ShapeFunction;
use std::rc::Rc;

use crate::{api::ui::scene::*, runtime::state::*};

/// One shape a configuration registered.
pub(crate) struct RegisteredSdfShape {
    pub(crate) id: u16,
    pub(crate) name: String,
    pub(crate) wgsl: String,
    /// Parameter names and defaults, in the order the shader binds them.
    pub(crate) params: Vec<(String, f64)>,
    /// The Lua distance function input regions sample, if it was given one.
    pub(crate) cpu: Option<morf_runtime::Handler>,
    /// The compiled `lua` function the shape is, drawn and measured alike.
    pub(crate) function: Option<Rc<ShapeFunction>>,
}

/// Rewrites every region naming a registered shape: as the rows its `cpu`
/// function puts inside, or as its box without one; then parses the result.
const EXPAND_REGION: &[u8] = br#"
local options, shapes, native = ...
local function rows(region, shape)
  local left, top = region.x or 0, region.y or 0
  local width, height = region.width or 0, region.height or 0
  local values = { half_width = width / 2, half_height = height / 2 }
  for _, name in ipairs(shape.params) do
    local value = region[name]
    if value == nil then value = shape.defaults[name] end
    values[name] = value
  end
  local groups, group = {}, {}
  for row = 0, height - 1 do
    local start
    for column = 0, width do
      local inside = column < width
        and shape.cpu(column + 0.5 - width / 2, row + 0.5 - height / 2, values) <= 0
      if inside and not start then
        start = column
      elseif not inside and start then
        group[#group + 1] = { x = left + start, y = top + row, width = column - start, height = 1 }
        start = nil
        if #group == 256 then
          groups[#groups + 1] = { width = 0, height = 0, regions = group }
          group = {}
        end
      end
    end
  end
  if #group > 0 then groups[#groups + 1] = { width = 0, height = 0, regions = group } end
  return { width = 0, height = 0, regions = groups }
end
local function expand(region)
  local out = {}
  for key, value in pairs(region) do out[key] = value end
  if type(region.regions) == "table" then
    local children = {}
    for index, child in ipairs(region.regions) do children[index] = expand(child) end
    out.regions = children
  end
  local shape = type(region.shape) == "string" and shapes[region.shape]
  if not shape then return out end
  if not shape.cpu then
    out.shape = "box"
    return out
  end
  local children = { rows(region, shape) }
  for _, child in ipairs(out.regions or {}) do children[#children + 1] = child end
  return { width = 0, height = 0, intersection = region.intersection, regions = children }
end
return native(expand(options))
"#;

pub(crate) fn install_sdf_shape_api<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
    ui: Table<'gc>,
) {
    let define = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let (name, spec): (LuaValue, LuaValue) = stack.consume(ctx)?;
        let LuaValue::String(name) = name else {
            return Err(HostError("ui.sdf_shape: the name must be a string".into()).into());
        };
        let LuaValue::Table(spec) = spec else {
            return Err(HostError("ui.sdf_shape: the shape must be a table".into()).into());
        };
        define(&state, ctx, &name.display_lossy().to_string(), spec).map_err(HostError)?;
        Ok(CallbackReturn::Return)
    });
    ui.set_field(ctx, "sdf_shape", define);
}

/// Whether `name` can be a WGSL and a Lua name alike.
fn identifier(name: &str) -> bool {
    name.chars()
        .next()
        .is_some_and(|first| first.is_ascii_alphabetic())
        && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

fn define<'gc>(
    state: &Rc<StateCell<ReactiveState>>,
    ctx: Context<'gc>,
    name: &str,
    spec: Table<'gc>,
) -> Result<(), String> {
    if !identifier(name) {
        return Err(format!(
            "ui.sdf_shape: `{name}` must start with a letter and hold only letters, digits and _"
        ));
    }
    if morf_value::region::Shape::parse(name).is_some() {
        return Err(format!("ui.sdf_shape: `{name}` is a built-in shape"));
    }
    let mut params = Vec::new();
    match spec.get_value(ctx, "params") {
        LuaValue::Nil => {}
        LuaValue::Table(table) => {
            for (key, value) in table.iter(ctx) {
                let LuaValue::String(key) = key else {
                    return Err(format!(
                        "ui.sdf_shape {name}: parameter names must be strings"
                    ));
                };
                let key = key.display_lossy().to_string();
                if !identifier(&key) || matches!(key.as_str(), "p" | "half") {
                    return Err(format!(
                        "ui.sdf_shape {name}: `{key}` cannot name a parameter"
                    ));
                }
                let value = match value {
                    LuaValue::Integer(value) => value as f64,
                    LuaValue::Number(value) => value,
                    _ => {
                        return Err(format!(
                            "ui.sdf_shape {name}: parameter `{key}` must default to a number"
                        ));
                    }
                };
                params.push((key, value));
            }
        }
        _ => return Err(format!("ui.sdf_shape {name}: params must be a table")),
    }
    params.sort_by(|left, right| left.0.cmp(&right.0));
    let cpu = match spec.get_value(ctx, "cpu") {
        LuaValue::Nil => None,
        LuaValue::Function(Function::Closure(closure)) => {
            Some(crate::vm::handler_store::register(ctx.stash(closure)))
        }
        _ => return Err(format!("ui.sdf_shape {name}: cpu must be a Lua function")),
    };
    let declared: Vec<String> = params.iter().map(|(name, _)| name.clone()).collect();
    let (wgsl, function) = match (spec.get_value(ctx, "lua"), spec.get_value(ctx, "wgsl")) {
        (LuaValue::Nil, LuaValue::String(wgsl)) => (wgsl.display_lossy().to_string(), None),
        (LuaValue::String(source), LuaValue::Nil) if cpu.is_none() => {
            let function =
                morf_shader::compile_shape(&source.display_lossy().to_string(), &declared)
                    .map_err(|found| morf_shader::report(name, &found))?;
            (function.wgsl.clone(), Some(Rc::new(function)))
        }
        (LuaValue::String(_), LuaValue::Nil) => {
            return Err(format!(
                "ui.sdf_shape {name}: a shape in Lua is its own twin, so it takes no cpu"
            ));
        }
        (LuaValue::Nil, _) => return Err(format!("ui.sdf_shape {name}: wgsl must be a string")),
        (_, LuaValue::Nil) => return Err(format!("ui.sdf_shape {name}: lua must be a string")),
        _ => return Err(format!("ui.sdf_shape {name}: takes lua or wgsl, not both")),
    };
    let mut state = state.borrow_mut();
    let id = state
        .scene_mut()
        .define_shape(name, &params)
        .map_err(|error| error.to_string())?;
    let shapes = state.sdf_shapes_mut();
    shapes.retain(|shape| shape.name != name);
    shapes.push(RegisteredSdfShape {
        id,
        name: name.to_owned(),
        wgsl,
        params,
        cpu,
        function,
    });
    shapes.sort_by_key(|shape| shape.id);
    Ok(())
}

/// A `cpu` function measuring a shape written in Lua: `(x, y, params)`, as
/// a shape in WGSL gives its own.
fn sampler<'gc>(ctx: Context<'gc>, function: Rc<ShapeFunction>) -> Callback<'gc> {
    Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let (x, y, params): (f64, f64, Table) = stack.consume(ctx)?;
        let param = |name: &str| match params.get_value(ctx, ctx.intern(name.as_bytes())) {
            LuaValue::Integer(value) => value as f32,
            LuaValue::Number(value) => value as f32,
            _ => 0.0,
        };
        let half = [param("half_width"), param("half_height")];
        let distance = function.distance([x as f32, y as f32], half, param);
        stack.replace(ctx, distance.map_or(f64::INFINITY, f64::from));
        Ok(CallbackReturn::Return)
    })
}

/// The registered shapes as the region expander reads them, or `None` when
/// there are none.
fn shapes_table<'gc>(
    ctx: Context<'gc>,
    state: &Rc<StateCell<ReactiveState>>,
) -> Result<Option<Table<'gc>>, String> {
    let state = state.borrow();
    if state.sdf_shapes().is_empty() {
        return Ok(None);
    }
    let shapes = Table::new(&ctx);
    for shape in state.sdf_shapes() {
        let entry = Table::new(&ctx);
        let names = Table::new(&ctx);
        let defaults = Table::new(&ctx);
        for (index, (name, value)) in shape.params.iter().enumerate() {
            names
                .set(ctx, index as i64 + 1, ctx.intern(name.as_bytes()))
                .map_err(|error| error.to_string())?;
            defaults
                .set(ctx, ctx.intern(name.as_bytes()), *value)
                .map_err(|error| error.to_string())?;
        }
        entry.set_field(ctx, "params", names);
        entry.set_field(ctx, "defaults", defaults);
        if let Some(cpu) = &shape.cpu {
            entry.set_field(
                ctx,
                "cpu",
                ctx.fetch(&crate::vm::handler_store::stashed(cpu)?),
            );
        } else if let Some(function) = &shape.function {
            entry.set_field(ctx, "cpu", sampler(ctx, Rc::clone(function)));
        }
        shapes
            .set(ctx, ctx.intern(shape.name.as_bytes()), entry)
            .map_err(|error| error.to_string())?;
    }
    Ok(Some(shapes))
}

/// `morf.window.region`: a region table parsed and read back, registered
/// shapes sampled into rows first.
pub(crate) fn region_callback<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
) -> Callback<'gc> {
    let native = ctx.stash(Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let options: Table = stack.consume(ctx)?;
        let region = crate::api::window::parse::parse_region(ctx, options, 0).map_err(HostError)?;
        stack.replace(ctx, crate::api::window::parse::region_to_lua(ctx, &region));
        Ok(CallbackReturn::Return)
    }));
    let expand = match Closure::load(ctx, Some("morf.window.region"), EXPAND_REGION) {
        Ok(closure) => ctx.stash(closure),
        Err(error) => panic!("morf.window.region's expander does not compile: {error}"),
    };
    Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let options: Table = stack.consume(ctx)?;
        let native = ctx.fetch(&native);
        let Some(shapes) = shapes_table(ctx, &state).map_err(HostError)? else {
            stack.replace(ctx, options);
            return Ok(CallbackReturn::Call {
                function: Function::Callback(native),
                then: None,
            });
        };
        stack.replace(ctx, (options, shapes, native));
        Ok(CallbackReturn::Call {
            function: Function::Closure(ctx.fetch(&expand)),
            then: None,
        })
    })
}
