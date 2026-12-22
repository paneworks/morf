//! Shapes registered with `ui.sdf_shape` measured on the CPU, by their own
//! function or their Lua twin, where an area hit by its shape is drawn with
//! one.

use luna::{Table, Value as LuaValue};

use crate::runtime::layout_host::call;
use crate::vm::types::Runtime;

impl Runtime {
    /// What registered shape `id` gives at `point`, or its `cpu` twin, measured
    /// from the layer's centre in its own frame, for a layer `half` wide and
    /// high with `params` in the order the shape declared them. `None` when
    /// it is neither in Lua nor has a twin, or answers no number.
    pub fn sdf_shape_distance(
        &mut self,
        id: u16,
        params: [f32; 4],
        half: [f32; 2],
        point: [f32; 2],
    ) -> Option<f32> {
        let (cpu, names) = {
            let state = self.reactive.borrow();
            let shape = state.sdf_shapes().iter().find(|shape| shape.id == id)?;
            let names: Vec<String> = shape.params.iter().map(|(name, _)| name.clone()).collect();
            if let Some(function) = &shape.function {
                let param = |name: &str| {
                    let lane = names.iter().position(|known| known == name);
                    lane.map_or(0.0, |lane| params[lane])
                };
                return function.distance(point, half, param);
            }
            (shape.cpu.clone()?, names)
        };
        let limits = self.limits;
        self.lua.enter(|ctx| {
            let values = Table::new(&ctx);
            values.set_field(ctx, "half_width", f64::from(half[0]));
            values.set_field(ctx, "half_height", f64::from(half[1]));
            for (name, value) in names.iter().zip(params) {
                values
                    .set(ctx, ctx.intern(name.as_bytes()), f64::from(value))
                    .ok()?;
            }
            let args = vec![
                LuaValue::Number(f64::from(point[0])),
                LuaValue::Number(f64::from(point[1])),
                LuaValue::Table(values),
            ];
            let answer = call(ctx, &cpu, args, limits, "ui.sdf_shape cpu").ok()?;
            match answer.first() {
                Some(LuaValue::Number(value)) if value.is_finite() => Some(*value as f32),
                Some(LuaValue::Integer(value)) => Some(*value as f32),
                _ => None,
            }
        })
    }
}
