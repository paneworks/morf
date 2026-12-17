-- morf's build, as recipes. This replaced the Makefile; there is no other.
--
--   make            the recipes, with what each of them says it does
--   make build      the binary
--   make test       the suite
--   make verify     the whole local gate
--   make dist       the binary for this machine's own libraries, not the store's
--   make bundle     a configuration and morf as one binary: target/dist/<name>
--   make install    /usr/bin/morf and /usr/share/morf/library (sudo)
--   make apply [--example NAME]   personal + system configuration and greetd (sudo)
--
-- At an oslo prompt in this directory `make` is enough; everywhere else it is `oslo make`.
-- CI has no oslo, so it calls the language's own tool -- nothing here is on the release path.

local make = oslo.make

local NAME = "morf"
local VERSION = oslo.fs.read("Cargo.toml"):match('\nversion%s*=%s*"([^"]+)"')
assert(VERSION, "Cargo.toml is missing its workspace version")

------------------------------------------------------------------ what was built

local function dim(text)
  return oslo.ui.style(text, { dim = true })
end

local function line(label, value)
  print(dim(oslo.ui.pad(label, 8)) .. value)
end

-- `1524720` -> `1,524,720`. A number this long is read in groups or not at all.
local function grouped(n)
  local text = tostring(math.floor(n))
  local out = text:sub(-3)
  local at = #text - 3
  while at > 0 do
    out = text:sub(math.max(1, at - 2), at) .. "," .. out
    at = at - 3
  end
  return out
end

-- The libraries a binary may take from the machine it runs on and still be a binary that runs
-- on any Linux desktop: the C library, the compiler's unwinder, and libxkbcommon, which every
-- Wayland desktop has because its compositor needs it. Wayland and Vulkan are not in the list
-- because the engine opens them at run time rather than linking them.
local HOST_LIBRARIES = {
  ["libc.so.6"] = true, ["libm.so.6"] = true, ["libpthread.so.0"] = true,
  ["libdl.so.2"] = true, ["librt.so.1"] = true, ["libgcc_s.so.1"] = true,
  ["ld-linux-x86-64.so.2"] = true, ["ld-linux-aarch64.so.1"] = true,
  ["libc.musl-x86_64.so.1"] = true, ["libxkbcommon.so.0"] = true,
}

-- Asked of the ELF, not assumed. `ldd` is not enough on its own: it prints "statically linked" for
-- a binary that still carries an INTERP and will not start. Four answers:
--
--   static     no interpreter, no libraries -- and, for this engine, no GPU driver either
--   system     host libraries only, through the host's own loader, no path into the Nix store
--   store      host libraries only, but through the store's loader: runs here, not elsewhere
--   dynamic    something else crept into the link
--
-- with the second value naming the loader, or what crept in.
local function linkage(path)
  local segments = oslo.run{ "readelf", "-l", path, capture = true }
  if not segments.ok then return nil end
  local dynamic = oslo.run{ "readelf", "-d", path, capture = true }
  local interpreter = (segments.out or ""):match("program interpreter: ([^%]]+)")
  local needed = {}
  local foreign = {}
  for library in (dynamic.out or ""):gmatch("%(NEEDED%)[^%[]*%[([^%]]+)%]") do
    needed[#needed + 1] = library
    if not HOST_LIBRARIES[library] then foreign[#foreign + 1] = library end
  end
  if not interpreter and #needed == 0 then return "static" end
  if #foreign > 0 then return "dynamic", table.concat(foreign, " ") end
  local runpath = (dynamic.out or ""):match("RUNPATH%)[^%[]*%[([^%]]+)%]")
    or (dynamic.out or ""):match("RPATH%)[^%[]*%[([^%]]+)%]") or ""
  -- A runpath is a path on this machine, whatever it names.
  if (interpreter or ""):find("/nix/store", 1, true) or runpath ~= "" then
    return "store", interpreter
  end
  return "system", interpreter
end

-- What was built, how big it is, and whether it needs anything on the target machine. Silent when
-- the artifact is not there, so a recipe that builds nothing does not pretend it did.
local function report(path)
  local stat = oslo.fs.stat(path)
  if not stat then return end
  local megabytes = ("%.2f MB"):format(stat.size / 1048576)

  print("")
  print(oslo.ui.title(("%s %s   %s"):format(NAME, VERSION, megabytes)))
  line("binary", path)
  -- Bytes beside megabytes: `1.45 MB` cannot be subtracted from last week's `1.42 MB` to get one.
  line("size", megabytes .. dim("   " .. grouped(stat.size) .. " bytes"))

  local kind, detail = linkage(path)
  if kind == "static" then
    line("linking", oslo.ui.style("✓ static", { fg = "green" }) ..
                    dim("   no runtime dependencies"))
  elseif kind == "system" then
    line("linking", oslo.ui.style("✓ system", { fg = "green" }) ..
                    dim("   the machine's own libraries, through " .. (detail or "its loader")))
  elseif kind == "store" then
    line("linking", oslo.ui.style("store", { fg = "green" }) ..
                    dim("   the store's loader and libraries; `make dist` for the machine's"))
  elseif kind == "dynamic" then
    line("linking", oslo.ui.style("dynamic", { fg = "yellow" }) ..
                    dim("   needs " .. (detail or "libraries") .. " on the target machine"))
  end
  print("")
end

-- The same, for artifacts whose exact path the build system decides. Walked with find rather than
-- globbed: oslo's `**` matches a single directory level, and build trees nest deeper than that.
local function report_found(root, pattern)
  local found = oslo.run{ "find", root, "-type", "f", "-name", pattern, capture = true }
  for path in (found.out or ""):gmatch("[^\n]+") do
    report(path)
    return
  end
end


make.recipe{ name = "version", desc = "what this checkout calls itself",
             run = function() print(("%s v%s"):format(NAME, VERSION)) end }

local function need(tool, why)
  assert(oslo.run{ "sh", "-c", "command -v " .. tool, capture = true }.ok, why)
end

make.recipe{
  name = "release",
  desc = "cut a version: --type patch | minor | major | M.m.p",
  params = { { "--type", desc = "patch | minor | major | M.m.p" } },
  run = function(a)
    need("git-rel", "git-rel is not installed; install it first")
    assert(type(a.type) == "string",
           "which release? make release --type patch|minor|major|M.m.p")
    sh.git("rel", a.type)
  end,
}

make.recipe{
  name = "changelog",
  desc = "regenerate CHANGELOG.md",
  run = function()
    need("git-cliff", "git-cliff is not installed; install it first")
    sh.git("cliff", "-o", "CHANGELOG.md")
  end,
}

---------------------------------------------------------------------------- rust

local EXAMPLE = os.getenv("EXAMPLE") or "examples/shells/impasto/shell/init.lua"

make.recipe{ name = "build", desc = "the workspace",
             run = function()
               sh.cargo("build", "--release", "--workspace")
               report("target/release/morf")
             end }
make.alias("b", "build")

make.recipe{
  name = "run",
  desc = "run a configuration: --example PATH",
  params = { { "--example", desc = "path to the Lua configuration", default = EXAMPLE } },
  run = function(a)
    local script = a.example or EXAMPLE
    sh.cargo("build", "--release", "--package", "morf-cli")
    local command = { "target/release/morf", script }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1], command[2] }
    end
    assert(oslo.run(command).ok, "morf exited with an error")
  end,
}
make.alias("r", "run")

make.recipe{
  name = "lua-test",
  desc = "the library's Lua specs, the default and adwaita kits' contract and the shipped skins' checks",
  run = function()
    sh.cargo("build", "--package", "morf-cli")
    local found = oslo.run{ "find", "library/tests", "-maxdepth", "1", "-name", "*_spec.lua", capture = true }
    local specs = {}
    for path in (found.out or ""):gmatch("[^\n]+") do specs[#specs + 1] = path end
    table.sort(specs)
    local command = { "target/debug/morf", "test", "--no-dbus" }
    for _, path in ipairs(specs) do command[#command + 1] = path end
    assert(oslo.run(command).ok, "a library spec failed")
    assert(oslo.run{ "target/debug/morf", "check", "--kit", "default", "--no-dbus" }.ok,
           "the default kit fails the widget contract")
    assert(oslo.run{ "target/debug/morf", "check", "--kit", "library/lib/kit/skins/adwaita/check.lua", "--no-dbus" }.ok,
           "the adwaita kit fails the widget contract")
    for _, skin in ipairs { "base", "adwaita", "pixel", "tsugumori", "material" } do
      assert(oslo.run{ "target/debug/morf", "check", "--skin", skin, "--no-dbus" }.ok, "skin " .. skin .. " fails its check")
    end
  end,
}

make.recipe{ name = "test", desc = "the suite", deps = { "lua-test" },
             run = function() sh.cargo("test", "--workspace", "--all-targets") end }
make.alias("t", "test")

make.recipe{
  name = "gpu-smoke",
  desc = "initialize the GPU and submit an SDF frame",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-render", "--example", "gpu_smoke")
    local command = { "target/release/examples/gpu_smoke" }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1] }
    end
    assert(oslo.run(command).ok, "GPU smoke failed")
  end,
}

make.recipe{
  name = "config-smoke",
  desc = "build every example's shaders and draw a frame on the GPU",
  run = function()
    -- The CPU gates say a configuration loads, lays out and paints. None of
    -- them say the driver will accept the shaders it declared: a pipeline that
    -- fails validation looks identical from the CPU side, and the first sign
    -- of it is a black screen or a panic in front of whoever ran it. This
    -- builds the pipelines and draws, for every example there is.
    sh.cargo("build", "--release", "--package", "morf-cli", "--example", "frame_bench")
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    local prefix = wrapper.ok and (wrapper.out or ""):match("[^\n]+") or nil
    local listed = oslo.run{ "sh", "-c", "ls examples/demos/*/*.lua", capture = true }
    assert(listed.ok, "no examples to check")
    local checked = 0
    for path in (listed.out or ""):gmatch("[^\n]+") do
      local command = { "target/release/examples/frame_bench", path, "gpu" }
      if prefix then
        command = { prefix, command[1], command[2], command[3] }
      end
      assert(oslo.run(command).ok, path .. " does not render")
      checked = checked + 1
    end
    print(("%d configurations rendered"):format(checked))
  end,
}

make.recipe{
  name = "wayland-smoke",
  desc = "present a layer surface and receive its frame callback",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-desktop", "--example", "layer_smoke")
    local command = { "target/release/examples/layer_smoke" }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1] }
    end
    assert(oslo.run(command).ok, "Wayland smoke failed")
  end,
}

make.recipe{
  name = "popup-smoke",
  desc = "present an xdg popup anchored to a layer-surface click",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-app", "--example", "popup_smoke")
    local command = { "target/release/examples/popup_smoke" }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1] }
    end
    assert(oslo.run(command).ok, "popup smoke failed")
  end,
}

make.recipe{
  name = "io-smoke",
  desc = "exchange bytes through a Unix-domain socket",
  run = function()
    sh.cargo("run", "--release", "--package", "morf-io", "--example", "socket_smoke")
  end,
}

make.recipe{
  name = "dbus-smoke",
  desc = "call and introspect the session message bus",
  run = function()
    sh.cargo("run", "--release", "--package", "morf-io", "--example", "dbus_smoke")
    sh.cargo("run", "--release", "--package", "morf-lua", "--example", "lua_dbus_smoke")
  end,
}

make.recipe{
  name = "pam-smoke",
  desc = "load PAM and reject invalid credentials",
  run = function()
    sh.cargo("run", "--release", "--package", "morf-system", "--example", "pam_smoke")
  end,
}

make.recipe{
  name = "udev-smoke",
  desc = "open the native kernel uevent monitor",
  run = function()
    sh.cargo("run", "--release", "--package", "morf-system", "--example", "udev_smoke")
  end,
}

make.recipe{ name = "test-all", desc = "the suite, with every feature on",
             run = function()
               sh.cargo("test", "--workspace", "--all-targets", "--all-features")
             end }

make.recipe{ name = "check", desc = "type-check every target",
             run = function() sh.cargo("check", "--workspace", "--all-targets") end }

make.recipe{
  name = "quickshell-inventory",
  desc = "inventory the pinned Quickshell API reference",
  run = function()
    assert(oslo.run{ "sh", "tools/quickshell-api-inventory.sh" }.ok,
           "Quickshell API inventory failed")
  end,
}

make.recipe{ name = "check-all", desc = "type-check every target, every feature",
             run = function()
               sh.cargo("check", "--workspace", "--all-targets", "--all-features")
             end }

make.recipe{ name = "clippy", desc = "clippy, with warnings denied",
             run = function()
               sh.cargo("clippy", "--workspace", "--all-targets", "--all-features", "--",
                        "-Dwarnings")
             end }

make.recipe{
  name = "rustdoc",
  desc = "build the docs, with warnings denied",
  run = function()
    local built = oslo.run{ "env", "RUSTDOCFLAGS=-Dwarnings",
                            "cargo", "doc", "--workspace", "--all-features", "--no-deps" }
    assert(built.ok, "rustdoc failed")
  end,
}

make.recipe{ name = "fmt", desc = "format the workspace",
             run = function() sh.cargo("fmt", "--all") end }

make.recipe{ name = "fmt-check", desc = "fail if anything is unformatted",
             run = function() sh.cargo("fmt", "--all", "--", "--check") end }

make.recipe{
  name = "rust-loc-check",
  desc = "fail when a Rust source exceeds 500 lines",
  run = function()
    local listed = oslo.run{
      "git", "ls-files", "--cached", "--others", "--exclude-standard", "--", "*.rs",
      capture = true,
    }
    assert(listed.ok, "could not inventory Rust sources")
    local oversized = {}
    for path in (listed.out or ""):gmatch("[^\n]+") do
      if not path:match("^xtra/") and not path:match("^vendor/") then
        local source = oslo.fs.read(path) or ""
        local _, lines = source:gsub("\n", "")
        if #source > 0 and source:sub(-1) ~= "\n" then lines = lines + 1 end
        if lines > 500 then
          oversized[#oversized + 1] = ("%s: %d lines"):format(path, lines)
        end
      end
    end
    table.sort(oversized)
    assert(#oversized == 0,
           "Rust sources exceed 500 lines:\n" .. table.concat(oversized, "\n"))
  end,
}

make.recipe{
  name = "layer-check",
  desc = "enforce PLAN.md's crate layering (tools/layers.py)",
  run = function()
    assert(oslo.run{ "python3", "tools/layers.py", "--strict" }.ok,
           "a crate breaks the layering; see tools/layers.py")
  end,
}

make.recipe{
  name = "docs-check",
  desc = "check the docs against the API the engine emits (tools/docs_check.py)",
  run = function()
    sh.cargo("build", "--package", "morf-cli")
    assert(oslo.run{ "env", "MORF_BIN=target/debug/morf", "python3", "tools/test_docs_check.py" }.ok,
           "the docs gate's own tests failed; see tools/test_docs_check.py")
    assert(oslo.run{ "env", "MORF_BIN=target/debug/morf", "python3", "tools/docs_check.py", "--strict" }.ok,
           "the documentation disagrees with the engine; see tools/docs_check.py")
  end,
}

make.recipe{
  name = "boundary-check",
  desc = "enforce the engine-only repository boundary",
  run = function()
    assert(not oslo.fs.stat("runtime"), "runtime/ must not contain engine implementations")
    assert(not oslo.fs.stat("crates/morf-widgets"), "widgets belong downstream")
    assert(not oslo.fs.stat("crates/patin"), "patin belongs downstream")
    local scan = oslo.run{
      "grep", "-RIl", "--exclude-dir=target", "-E", "patin|morf-widgets",
      "crates", "examples", capture = true,
    }
    assert(not scan.ok, "downstream widget or shell ownership leaked into morf")
  end,
}

make.recipe{ name = "clean", desc = "remove every build output",
             run = function() sh.cargo("clean") end }

make.recipe{ name = "compile", desc = "clean, then build", deps = { "clean", "build" } }
make.alias("c", "compile")

-- The binary as it leaves the shell: the same code, linked for the machine rather than for the
-- store. The host's own loader by absolute path, no runpath into /nix/store, and the libraries it
-- names -- libc, libgcc, libxkbcommon -- found on the machine at run time. Then Vulkan, Wayland
-- and PAM are the machine's too, which is the point: a binary through the store's loader loads the
-- store's PAM, whose password helper is not setuid on this machine, and cannot check a password.
--
-- Its own target directory, because the flags differ from an ordinary build and sharing one would
-- rebuild the workspace on every switch. Checked by starting it with an empty environment: a
-- binary that only runs from inside the shell that built it is not one that runs elsewhere.
--
-- And run it outside the shell. Inside, two of the shell's variables undo the build: its library
-- path puts the store's PAM and Vulkan loader in front of the machine's, and its data directories
-- list only store paths, so the Vulkan loader never finds the machine's driver manifests under
-- /usr/share. From inside, unset both -- the recipe prints the line.
make.recipe{
  name = "dist",
  desc = "the binary for the machine's own libraries: target/dist/release/morf",
  run = function()
    local flags = "-C link-arg=-Wl,--dynamic-linker=/lib64/ld-linux-x86-64.so.2"
    -- The shell's linker flags carry an rpath to the shell's own output, a
    -- directory that exists nowhere. Everything else in them stays: the
    -- store's libraries are still where the symbols are resolved at link.
    local ldflags = (os.getenv("NIX_LDFLAGS") or ""):gsub("%-rpath%s+%S+", "")
    -- The linker's environment is not part of cargo's fingerprint, and a
    -- missing binary is copied back from deps/ rather than linked again, so
    -- the package's own artifacts go first: then the link is made afresh.
    sh.cargo("clean", "--release", "--package", "morf-cli", "--target-dir", "target/dist")
    -- The wrapper that adds store paths to the runpath reads the variable
    -- with the target's suffix; the plain name is kept for whoever reads it.
    -- `RUSTFLAGS` outranks `CARGO_BUILD_RUSTFLAGS`, so the shell's flags, if
    -- it has any, do not reach this link.
    assert(oslo.run{
      "env", "NIX_DONT_SET_RPATH=1", "NIX_DONT_SET_RPATH_x86_64_unknown_linux_gnu=1",
      "NIX_LDFLAGS=" .. ldflags, "RUSTFLAGS=" .. flags,
      "cargo", "build", "--release", "--package", "morf-cli", "--target-dir", "target/dist",
    }.ok, "the dist build failed")
    local path = "target/dist/release/morf"
    report(path)
    local kind, detail = linkage(path)
    assert(kind == "system", ("%s is %s: %s"):format(path, kind, detail or ""))
    local started = oslo.run{ "env", "-i", path, "--version", capture = true }
    assert(started.ok, "the dist binary does not start with an empty environment")
    print("run it outside the shell, or from inside as")
    print("  env -u LD_LIBRARY_PATH -u XDG_DATA_DIRS " .. path .. " ...")
  end,
}

-- Optional standalone bundles for distributing an individual widget.
-- Shell, lock and greeter normally use the same morf executable and installed Lua.
make.recipe{
  name = "bundle",
  desc = "a configuration and morf as one binary: target/dist/<name>",
  params = {
    { "--example", desc = "path to the Lua configuration", default = EXAMPLE },
    { "--name", desc = "what to call the binary", default = "" },
  },
  deps = { "dist" },
  run = function(a)
    local script = a.example or EXAMPLE
    local name = a.name
    if name == nil or name == "" then name = script:match("([^/]+)%.lua$") or "bundle" end
    local output = "target/dist/" .. name
    assert(oslo.run{ "target/dist/release/morf", "bundle", script, "-o", output }.ok, "the bundle failed")
    report(output)
    print("run it outside the shell, or from inside as")
    print("  env -u LD_LIBRARY_PATH -u XDG_DATA_DIRS " .. output .. " [-- args...]")
  end,
}

-- One runtime for shell, lock and greet. Prepare as the user; only the
-- system-file commit runs through sudo. User migration follows a successful install.
make.recipe{
  name = "install",
  desc = "install /usr/bin/morf and /usr/share/morf/library (sudo); retire ~/.local/bin/morf",
  deps = { "dist" },
  run = function()
    assert(oslo.run{ "python3", "tools/install-system.py", "stage-runtime", "target/install-runtime" }.ok, "staging failed")
    assert(oslo.run{ "sudo", "/usr/bin/python3", "tools/install-system.py", "commit", "target/install-runtime" }.ok, "system install failed")
    assert(oslo.run{ "python3", "tools/install-system.py", "finish-runtime" }.ok, "user migration failed")
  end,
}
make.alias("i", "install")

make.recipe{
  name = "apply",
  desc = "apply the shell to your config and /etc/xdg/morf; configure greetd (sudo)",
  params = { { "--example", desc = "shell name; defaults to your currently selected shell" } },
  run = function(a)
    local args = { "python3", "tools/install-system.py", "stage-config", "target/apply-config" }
    if a.example and a.example ~= "" then args[#args+1]="--example" args[#args+1]=a.example end
    assert(oslo.run(args).ok, "config staging failed")
    assert(oslo.run{ "sudo", "/usr/bin/python3", "tools/install-system.py", "commit", "target/apply-config" }.ok, "system apply failed")
    assert(oslo.run{ "python3", "tools/install-system.py", "apply-user", "target/apply-config" }.ok, "user apply failed")
  end,
}

-- The link the ordinary build makes, held to: only the machine's libraries may be dynamic.
-- Anything else appearing in NEEDED -- a crate growing a native dependency -- fails the gate here
-- rather than on somebody else's machine.
make.recipe{
  name = "link-check",
  desc = "fail if the binary needs anything but the machine's libraries",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-cli")
    local kind, detail = linkage("target/release/morf")
    assert(kind == "static" or kind == "system" or kind == "store",
           ("target/release/morf needs %s"):format(detail or "libraries it should not"))
    print("target/release/morf: " .. kind .. (detail and ("   " .. detail) or ""))
  end,
}

make.recipe{
  name = "verify",
  desc = "the whole local gate",
  deps = { "boundary-check", "layer-check", "docs-check", "rust-loc-check", "fmt-check", "check", "test",
           "check-all", "test-all", "clippy", "rustdoc", "link-check" },
}
make.alias("v", "verify")

make.recipe{
  name = "nix-build",
  desc = "build the Nix package: the engine and its Lua library",
  run = function()
    sh.nix("build", "--accept-flake-config", "--no-update-lock-file", ".#morf")
  end,
}

make.recipe{
  name = "nix-check",
  desc = "check the Nix package and installed Lua library",
  run = function()
    sh.nix("flake", "check", "--accept-flake-config", "--no-update-lock-file", "--print-build-logs")
  end,
}
