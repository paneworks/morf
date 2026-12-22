use morf_app::Output;
use morf_host::lock::WorkerCommand;
use morf_host::process::supervisor::LoadPolicy;
use morf_host::process::supervisor::known_outputs;
use morf_host::process::supervisor::lua_screen;
use morf_host::process::supervisor::named_screens;
use morf_host::process::supervisor::store_outputs;
use morf_host::process::workers::handle_worker_command;
use morf_lua::{Limits, Runtime};

// The compositor's output list reaching every worker's `morf.screens`.

#[test]
fn named_screen_set_tracks_hotplug_identity() {
    let screens = [
        Output {
            id: 7,
            name: Some("eDP-1".to_owned()),
            position: Some((0, 0)),
            size: Some((1920, 1080)),
            scale: 1,
            ..Output::default()
        },
        Output {
            id: 9,
            name: Some("DP-2".to_owned()),
            position: Some((1920, 0)),
            size: Some((2560, 1440)),
            scale: 2,
            ..Output::default()
        },
    ];

    let names = named_screens(&screens).unwrap();

    assert_eq!(names.keys().cloned().collect::<Vec<_>>(), ["DP-2", "eDP-1"]);
    assert_eq!(names["DP-2"].id, 9);
}

#[test]
fn an_output_without_a_size_waits_for_one() {
    let lit = Output {
        id: 1,
        name: Some("eDP-1".to_owned()),
        size: Some((1920, 1080)),
        ..Output::default()
    };
    let dark = Output {
        id: 2,
        name: Some("DP-2".to_owned()),
        ..Output::default()
    };
    let names = named_screens(&[lit, dark.clone()]).unwrap();
    assert_eq!(names.keys().collect::<Vec<_>>(), ["eDP-1"]);
    assert!(
        named_screens(std::slice::from_ref(&dark))
            .unwrap()
            .is_empty()
    );
    let sized = Output {
        size: Some((2560, 1440)),
        ..dark
    };
    assert_eq!(named_screens(&[sized]).unwrap().len(), 1);
}

#[test]
fn a_hotplug_reaches_every_worker_runtime() {
    let screens = [
        Output {
            id: 7,
            name: Some("eDP-1".to_owned()),
            position: Some((0, 0)),
            size: Some((1920, 1080)),
            scale: 1,
            transform: "normal",
            ..Output::default()
        },
        Output {
            id: 9,
            name: Some("DP-2".to_owned()),
            position: Some((1920, 0)),
            size: Some((2560, 1440)),
            scale: 2,
            transform: "normal",
            ..Output::default()
        },
    ];
    // The supervisor only tells the workers when the topology actually moved.
    assert!(store_outputs(&screens));
    assert!(!store_outputs(&screens));
    assert_eq!(
        known_outputs()
            .iter()
            .map(|screen| screen.name.clone())
            .collect::<Vec<_>>(),
        ["eDP-1", "DP-2"]
    );
    let own = lua_screen(&screens[1]);
    let mut runtime = Runtime::for_screen(Limits::default(), own.clone());

    let update = handle_worker_command(
        &mut runtime,
        Some(&own),
        &LoadPolicy::default(),
        WorkerCommand::Screens(screens.to_vec()),
    );

    assert!(!update.repaint);
    runtime
        .execute(
            "screens.lua",
            br#"
                assert(#morf.screens == 2)
                assert(morf.screens[1].name == "DP-2")
                assert(morf.screens[1].x == 1920)
                assert(morf.screens[1].device_pixel_ratio == 2)
                assert(morf.screens[2].name == "eDP-1")
                assert(morf.screens[2].width == 1920)
            "#,
        )
        .unwrap();
    // Left as the rest of the suite expects to find it.
    store_outputs(&[]);
}
