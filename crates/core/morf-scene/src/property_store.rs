//! Inline storage for static and animated scene property values.

use crate::Value;

#[derive(Clone, Debug)]
pub(crate) enum SlotValue {
    Static(Value),
    Animated(Box<(Value, Value)>),
}

impl SlotValue {
    #[inline]
    pub(crate) fn current(&self) -> &Value {
        match self {
            Self::Static(value) => value,
            Self::Animated(pair) => &pair.0,
        }
    }

    #[inline]
    pub(crate) fn target(&self) -> &Value {
        match self {
            Self::Static(value) => value,
            Self::Animated(pair) => &pair.1,
        }
    }

    /// Assigns both current and target to `value`, returning `(current_changed, target_changed)`.
    pub(crate) fn set_static(&mut self, value: Value) -> (bool, bool) {
        match self {
            Self::Static(current) => {
                if *current == value {
                    (false, false)
                } else {
                    *current = value;
                    (true, true)
                }
            }
            Self::Animated(pair) => {
                let current_changed = pair.0 != value;
                let target_changed = pair.1 != value;
                *self = Self::Static(value);
                (current_changed, target_changed)
            }
        }
    }

    /// Updates target while preserving current, returning whether target changed.
    pub(crate) fn set_target(&mut self, value: Value) -> bool {
        match self {
            Self::Static(current) => {
                if *current == value {
                    return false;
                }
                let prev = std::mem::replace(current, Value::Nil);
                *self = Self::Animated(Box::new((prev, value)));
                true
            }
            Self::Animated(pair) => {
                if pair.1 == value {
                    return false;
                }
                if pair.0 == value {
                    *self = Self::Static(value);
                } else {
                    pair.1 = value;
                }
                true
            }
        }
    }

    /// Updates current while preserving target, returning whether current changed.
    pub(crate) fn set_current(&mut self, value: Value) -> bool {
        match self {
            Self::Static(current) => {
                if *current == value {
                    return false;
                }
                let target = std::mem::replace(current, Value::Nil);
                *self = Self::Animated(Box::new((value, target)));
                true
            }
            Self::Animated(pair) => {
                if pair.0 == value {
                    return false;
                }
                pair.0 = value;
                true
            }
        }
    }

    /// Updates both current and target independently, returning `(current_changed, target_changed)`.
    pub(crate) fn set_both(&mut self, current: Value, target: Value) -> (bool, bool) {
        if current == target {
            return self.set_static(current);
        }
        match self {
            Self::Static(prev) => {
                let current_changed = *prev != current;
                let target_changed = *prev != target;
                *self = Self::Animated(Box::new((current, target)));
                (current_changed, target_changed)
            }
            Self::Animated(pair) => {
                let current_changed = pair.0 != current;
                let target_changed = pair.1 != target;
                pair.0 = current;
                pair.1 = target;
                (current_changed, target_changed)
            }
        }
    }

    /// Collapses an animated slot back to static at its current value.
    pub(crate) fn settle(&mut self) {
        if let Self::Animated(pair) = self {
            let current = std::mem::replace(&mut pair.0, Value::Nil);
            *self = Self::Static(current);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn static_and_animated_transitions_report_changes() {
        let mut slot = SlotValue::Static(Value::Number(10.0));
        assert_eq!(slot.current(), &Value::Number(10.0));
        assert_eq!(slot.target(), &Value::Number(10.0));
        assert_eq!(slot.set_static(Value::Number(10.0)), (false, false));
        assert_eq!(slot.set_static(Value::Number(20.0)), (true, true));
        assert!(slot.set_target(Value::Number(50.0)));
        assert_eq!(slot.current(), &Value::Number(20.0));
        assert_eq!(slot.target(), &Value::Number(50.0));
        assert!(slot.set_current(Value::Number(35.0)));
        slot.settle();
        assert!(matches!(slot, SlotValue::Static(Value::Number(35.0))));
    }
}
