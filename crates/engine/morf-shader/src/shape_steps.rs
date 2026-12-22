//! A shape's program as steps the CPU runs, one point at a time.
//!
//! Every value is four numbers: a vector's components, or a number or a
//! truth (1 or 0) in all four, so a number meets a vector with no cast.

use std::collections::HashMap;

use crate::diagnostics::Diagnostic;
use crate::ir::{BinOp, Block, Builtin, Expr, Stmt, UnOp};
use crate::limits::MAX_LOOP_WORK;
use crate::shape_builtins::{apply, provides};
use crate::types::{Type, Value};

pub(crate) type Lanes = [f32; 4];

#[derive(Clone, Debug)]
enum Term {
    Constant(Lanes),
    Input(usize),
    Local(usize),
    Negate(Box<Term>),
    Not(Box<Term>),
    Binary(BinOp, Box<Term>, Box<Term>),
    Call(Builtin, usize, Vec<Term>),
    /// The components of each term in turn, or the one number in all.
    Build(Vec<(Term, usize)>),
    Pick(Box<Term>, [u8; 4], usize),
}

#[derive(Clone, Debug)]
enum Step {
    Set(usize, Term),
    If(Vec<(Term, Vec<Step>)>, Vec<Step>),
    Loop {
        guard: u32,
        body: Vec<Step>,
        next: Vec<Step>,
    },
    Break,
    Continue,
    Return(Term),
}

/// How a run of steps ended.
enum Flow {
    On,
    Break,
    Continue,
    Return(f32),
}

#[derive(Clone, Debug)]
pub(crate) struct Steps {
    steps: Vec<Step>,
    locals: usize,
}

impl Steps {
    /// The steps of `body`, reporting what only a GPU could run.
    pub(crate) fn build(body: &Block, line: u32, diagnostics: &mut Vec<Diagnostic>) -> Self {
        let mut builder = Builder {
            slots: HashMap::new(),
            line,
            diagnostics,
        };
        let steps = builder.block(body);
        Self {
            steps,
            locals: builder.slots.len(),
        }
    }

    pub(crate) fn run(&self, inputs: &[Lanes]) -> Option<f32> {
        let mut machine = Machine {
            inputs,
            locals: vec![[0.0; 4]; self.locals],
            work: 0,
        };
        match machine.run(&self.steps) {
            Flow::Return(value) => Some(value),
            _ => None,
        }
    }
}

struct Builder<'d> {
    slots: HashMap<String, usize>,
    line: u32,
    diagnostics: &'d mut Vec<Diagnostic>,
}

impl Builder<'_> {
    fn refuse(&mut self, what: &str) -> Term {
        self.diagnostics.push(
            Diagnostic::new(self.line, format!("a shape cannot use {what}")).note(
                "it takes numbers, vectors, comparisons, branches, loops and the math functions",
            ),
        );
        Term::Constant([0.0; 4])
    }

    fn slot(&mut self, name: &str) -> usize {
        let next = self.slots.len();
        *self.slots.entry(name.to_owned()).or_insert(next)
    }

    fn block(&mut self, block: &Block) -> Vec<Step> {
        let mut steps = Vec::with_capacity(block.0.len());
        for statement in &block.0 {
            match statement {
                Stmt::Line(line) => self.line = *line,
                Stmt::Let { name, value, .. }
                | Stmt::Assign {
                    target: name,
                    value,
                } => {
                    let value = self.term(value);
                    let slot = self.slot(name);
                    steps.push(Step::Set(slot, value));
                }
                Stmt::If { arms, otherwise } => {
                    let arms = arms
                        .iter()
                        .map(|(condition, body)| (self.term(condition), self.block(body)))
                        .collect();
                    let otherwise = otherwise.as_ref().map(|body| self.block(body));
                    steps.push(Step::If(arms, otherwise.unwrap_or_default()));
                }
                Stmt::Loop {
                    guard,
                    body,
                    continuing,
                    ..
                } => steps.push(Step::Loop {
                    guard: *guard,
                    body: self.block(body),
                    next: self.block(continuing),
                }),
                Stmt::Break => steps.push(Step::Break),
                Stmt::Continue => steps.push(Step::Continue),
                Stmt::Discard => {
                    self.refuse("`discard()`");
                }
                Stmt::Return(value) => {
                    let value = self.term(value);
                    steps.push(Step::Return(value));
                }
            }
        }
        steps
    }

    fn term(&mut self, expression: &Expr) -> Term {
        let ty = expression.ty();
        if !matches!(
            ty,
            Type::F32 | Type::AbstractInt | Type::Bool | Type::Poison
        ) && !ty.is_vector()
        {
            return self.refuse(&format!("{ty}"));
        }
        match expression {
            Expr::Literal(value) => Term::Constant([number(*value); 4]),
            Expr::Local { name, .. } => Term::Local(self.slot(name)),
            Expr::Input { index, .. } => Term::Input(*index),
            Expr::Unary { op, value, .. } => {
                let value = Box::new(self.term(value));
                match op {
                    UnOp::Negate => Term::Negate(value),
                    UnOp::Not => Term::Not(value),
                    UnOp::BitNot => self.refuse("`~`"),
                }
            }
            Expr::Binary {
                op, left, right, ..
            } => {
                if op.is_bitwise() {
                    return self.refuse(&format!("`{}`", op.wgsl()));
                }
                let (left, right) = (self.term(left), self.term(right));
                Term::Binary(*op, Box::new(left), Box::new(right))
            }
            Expr::Call { builtin, args, .. } => {
                if !provides(*builtin) {
                    return self.refuse(&format!("`{}`", builtin.wgsl()));
                }
                let width = args.iter().map(|arg| arg.ty().components()).max();
                let args = args.iter().map(|arg| self.term(arg)).collect();
                Term::Call(*builtin, usize::from(width.unwrap_or(1)), args)
            }
            Expr::Construct { args, .. } => Term::Build(
                args.iter()
                    .map(|arg| (self.term(arg), usize::from(arg.ty().components())))
                    .collect(),
            ),
            Expr::Swizzle {
                value,
                components,
                len,
                ..
            } => Term::Pick(Box::new(self.term(value)), *components, usize::from(*len)),
            Expr::Param { .. } | Expr::Index { .. } | Expr::Array { .. } => self.refuse("a list"),
        }
    }
}

fn number(value: Value) -> f32 {
    match value {
        Value::F32(value) => value,
        Value::Int(value) => value as f32,
        Value::I32(value) => value as f32,
        Value::Bool(value) => truth(value)[0],
    }
}

fn truth(value: bool) -> Lanes {
    [if value { 1.0 } else { 0.0 }; 4]
}

struct Machine<'i> {
    inputs: &'i [Lanes],
    locals: Vec<Lanes>,
    work: u64,
}

impl Machine<'_> {
    fn run(&mut self, steps: &[Step]) -> Flow {
        for step in steps {
            let flow = match step {
                Step::Set(slot, value) => {
                    self.locals[*slot] = self.value(value);
                    Flow::On
                }
                Step::If(arms, otherwise) => {
                    let taken = arms
                        .iter()
                        .find(|(condition, _)| self.value(condition)[0] != 0.0)
                        .map_or(otherwise, |(_, body)| body);
                    self.run(taken)
                }
                Step::Loop { guard, body, next } => self.turns(*guard, body, next),
                Step::Break => Flow::Break,
                Step::Continue => Flow::Continue,
                Step::Return(value) => Flow::Return(self.value(value)[0]),
            };
            if !matches!(flow, Flow::On) {
                return flow;
            }
        }
        Flow::On
    }

    /// A loop, stopped by its guard and the shared budget as the emitted one.
    fn turns(&mut self, guard: u32, body: &[Step], next: &[Step]) -> Flow {
        for _ in 0..guard {
            if self.work >= MAX_LOOP_WORK {
                break;
            }
            self.work += 1;
            match self.run(body) {
                Flow::Break => break,
                Flow::Return(value) => return Flow::Return(value),
                Flow::On | Flow::Continue => {}
            }
            self.run(next);
        }
        Flow::On
    }

    fn value(&self, term: &Term) -> Lanes {
        match term {
            Term::Constant(value) => *value,
            Term::Input(index) => self.inputs.get(*index).copied().unwrap_or([0.0; 4]),
            Term::Local(slot) => self.locals[*slot],
            Term::Negate(value) => self.value(value).map(|lane| -lane),
            Term::Not(value) => truth(self.value(value)[0] == 0.0),
            Term::Binary(op, left, right) => self.binary(*op, left, right),
            Term::Call(builtin, width, args) => {
                let mut values = [[0.0; 4]; 3];
                for (value, arg) in values.iter_mut().zip(args) {
                    *value = self.value(arg);
                }
                apply(*builtin, *width, values)
            }
            Term::Build(parts) => {
                if let [(only, 1)] = parts.as_slice() {
                    return self.value(only);
                }
                let mut out = [0.0; 4];
                let mut lane = 0;
                for (part, width) in parts {
                    let value = self.value(part);
                    for component in &value[..*width] {
                        if let Some(slot) = out.get_mut(lane) {
                            *slot = *component;
                        }
                        lane += 1;
                    }
                }
                out
            }
            Term::Pick(value, components, len) => {
                let value = self.value(value);
                if *len == 1 {
                    return [value[usize::from(components[0])]; 4];
                }
                let mut out = [0.0; 4];
                for (slot, component) in out.iter_mut().zip(&components[..*len]) {
                    *slot = value[usize::from(*component)];
                }
                out
            }
        }
    }

    fn binary(&self, op: BinOp, left: &Term, right: &Term) -> Lanes {
        let a = self.value(left);
        match op {
            BinOp::And if a[0] == 0.0 => return a,
            BinOp::Or if a[0] != 0.0 => return a,
            _ => {}
        }
        let b = self.value(right);
        let each = |f: fn(f32, f32) -> f32| std::array::from_fn(|lane| f(a[lane], b[lane]));
        match op {
            BinOp::Add => each(|a, b| a + b),
            BinOp::Sub => each(|a, b| a - b),
            BinOp::Mul => each(|a, b| a * b),
            BinOp::Div => each(|a, b| a / b),
            BinOp::Mod => each(|a, b| a % b),
            BinOp::Less => truth(a[0] < b[0]),
            BinOp::LessEqual => truth(a[0] <= b[0]),
            BinOp::Greater => truth(a[0] > b[0]),
            BinOp::GreaterEqual => truth(a[0] >= b[0]),
            BinOp::Equal => truth(a[0] == b[0]),
            BinOp::NotEqual => truth(a[0] != b[0]),
            _ => b,
        }
    }
}
