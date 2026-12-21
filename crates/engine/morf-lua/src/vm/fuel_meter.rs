//! The Lua instructions this thread has run: every finished slice of every
//! executor, and the running slice's share so far. `morf.fuel()` reads it.

use std::cell::{Cell, RefCell};

thread_local! {
    static SPENT: Cell<u64> = const { Cell::new(0) };
    static SLICES: RefCell<Vec<i32>> = const { RefCell::new(Vec::new()) };
}

/// Marks a slice of `allowance` as running, until [`end_slice`].
pub(crate) fn begin_slice(allowance: i32) {
    SLICES.with(|slices| slices.borrow_mut().push(allowance));
}

/// Ends the innermost slice, charging the `consumed` it ran.
pub(crate) fn end_slice(consumed: u64) {
    SLICES.with(|slices| slices.borrow_mut().pop());
    SPENT.with(|spent| spent.set(spent.get().saturating_add(consumed)));
}

/// What has run so far, `remaining` being the fuel the innermost running
/// slice has left.
pub(crate) fn spent(remaining: i32) -> u64 {
    let running = SLICES
        .with(|slices| slices.borrow().last().copied())
        .map_or(0, |allowance| {
            allowance.saturating_sub(remaining).max(0) as u64
        });
    SPENT.with(Cell::get).saturating_add(running)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_nested_slice_charges_its_own_work_once() {
        let before = spent(0);
        begin_slice(100);
        assert_eq!(spent(90) - before, 10);
        begin_slice(50);
        assert_eq!(spent(20), before + 30);
        end_slice(30);
        assert_eq!(spent(80) - before, 50);
        end_slice(25);
        assert_eq!(spent(0) - before, 55);
    }
}
