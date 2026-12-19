//! Runnable Rust desktop application embedding Morf's Lua UI DSL.
//!
//! Run with:
//!   `cargo run --release -p morf --example task_studio`

use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use morf::{App, Json};
use serde::Serialize;

#[derive(Clone, Serialize)]
struct Task {
    id: i64,
    title: String,
    done: bool,
}

#[derive(Clone, Serialize)]
struct Stats {
    total: usize,
    done: usize,
}

struct TaskStore {
    next_id: i64,
    tasks: Vec<Task>,
    rev: i64,
}

impl TaskStore {
    fn new() -> Self {
        Self {
            next_id: 4,
            tasks: vec![
                Task {
                    id: 1,
                    title: "Embed Morf as a Rust crate".to_owned(),
                    done: true,
                },
                Task {
                    id: 2,
                    title: "Call Rust store directly from Lua UI".to_owned(),
                    done: true,
                },
                Task {
                    id: 3,
                    title: "Switch skins live in the header bar".to_owned(),
                    done: false,
                },
            ],
            rev: 0,
        }
    }

    fn bump(&mut self) -> i64 {
        self.rev += 1;
        self.rev
    }
}

fn main() -> Result<(), String> {
    let store = Arc::new(Mutex::new(TaskStore::new()));
    let list_store = Arc::clone(&store);
    let add_store = Arc::clone(&store);
    let toggle_store = Arc::clone(&store);
    let remove_store = Arc::clone(&store);
    let stats_store = Arc::clone(&store);

    App::new()
        .skin("adwaita")
        .ui_source(include_str!("task_studio.lua"))
        .signal("uptime", "0s")
        .signal("store.rev", 0_i64)
        .module("store", |m| {
            m.fn0("list", move || {
                let s = list_store.lock().unwrap();
                Json(s.tasks.clone())
            });
            m.fn0("stats", move || {
                let s = stats_store.lock().unwrap();
                let done = s.tasks.iter().filter(|t| t.done).count();
                Json(Stats {
                    total: s.tasks.len(),
                    done,
                })
            });
            m.fn1("add", move |title: String| {
                let mut s = add_store.lock().unwrap();
                let id = s.next_id;
                s.next_id += 1;
                s.tasks.push(Task {
                    id,
                    title,
                    done: false,
                });
                let rev = s.bump();
                morf::set_shared("store.rev", rev);
                id
            });
            m.fn1("toggle", move |id: i64| {
                let mut s = toggle_store.lock().unwrap();
                if let Some(task) = s.tasks.iter_mut().find(|t| t.id == id) {
                    task.done = !task.done;
                }
                let rev = s.bump();
                morf::set_shared("store.rev", rev);
            });
            m.fn1("remove", move |id: i64| {
                let mut s = remove_store.lock().unwrap();
                s.tasks.retain(|t| t.id != id);
                let rev = s.bump();
                morf::set_shared("store.rev", rev);
            });
        })
        .on_start(|handle| {
            std::thread::spawn(move || {
                let started = Instant::now();
                loop {
                    std::thread::sleep(Duration::from_secs(1));
                    handle.set("uptime", format!("{}s", started.elapsed().as_secs()));
                }
            });
        })
        .run()
}
