//! `morf.http`: fetching from the web without stalling a frame.
//!
//! ```lua
//! local handle = morf.http.request {
//!     url = "https://api.example.com/v1/items",
//!     method = "POST",               -- default GET, or POST when a body is given
//!     headers = { authorization = "Bearer ..." },
//!     body = "raw bytes",            -- or
//!     json = { name = "x" },         -- encoded, and content-type set to match
//!     timeout_ms = 15000,            -- whole exchange; at most 120000
//!     max_bytes = 8 * 1024 * 1024,   -- the body refused past this; at most 64 MiB
//!     on_done = function(response) end,
//! }
//! handle:cancel()   -- on_done will not be called; false if it already was
//! handle:done()     -- answered or cancelled
//!
//! morf.http.get(url, function(response) end)
//! morf.http.get(url, { headers = ... }, function(response) end)
//! morf.http.post(url, "raw body", function(response) end)
//! morf.http.post(url, { a = 1 }, { headers = ... }, function(response) end) -- a table is sent as JSON
//! morf.encoding.url_encode("a b")        --> "a%20b"
//! morf.encoding.url_decode("a%20b")      --> "a b"
//! morf.http.query { q = "x y", n = 2 } --> "n=2&q=x%20y"
//! ```
//!
//! A response is `{ ok, status, headers, body, url, error, error_kind, json }`: `ok` is a
//! 2xx status; `headers` has lowercased names, a repeated one joined by `, `; `url` is where the answer came
//! from after redirects; `json()` decodes the body and returns `nil, message`
//! when it is not JSON. Any status is a response — a 404 is `ok = false` with
//! its `status` and `body`. A request that got no response at all (bad URL,
//! refused, timed out, too large, cancelled) is `ok = false`, `status = 0` and
//! `error` saying why (`cancelled` is never seen: a cancelled request does
//! not call back), with `error_kind` one of `timed_out`, `invalid`, `http`
//! or `other`. Those are the failures a configuration should expect,
//! so they arrive in the callback; only a malformed call raises.
//!
//! The request runs on a worker thread and `on_done` runs on the main loop,
//! like every other callback here, so it may touch signals and nodes. The
//! engine holds the callback, not the other way round: a reload drops every
//! request the old configuration made, and their answers go nowhere. At
//! most sixteen requests are on the wire at once across the process, the
//! rest queue; redirects are followed up to ten deep.

use luna::{
    Callback, CallbackReturn, Closure, Context, Executor, Function, StashedTable, StashedUserData,
    Table, UserData, UserRef, Value as LuaValue, Variadic,
};
use morf_io::{HttpRequest, HttpResponse, HttpTask};
use std::rc::Rc;

use crate::{
    Limits, api::ui::scene::*, runtime::state::*, vm::execute::drive_executor, vm::loader::*,
    vm::permissions::gated,
};
use morf_runtime::Handler;

/// The tags `morf.json` puts on decoded tables, so `response.json()` returns
/// the same kind of value `morf.json.decode` does and it encodes back the same.
#[derive(Clone)]
pub(crate) struct JsonKinds {
    pub(crate) array: StashedTable,
    pub(crate) object: StashedTable,
    pub(crate) null: StashedUserData,
}

pub(crate) use morf_io::HttpHandle as HttpHandleState;

/// A request in flight and who is owed its answer.
pub(crate) struct PendingHttp {
    pub(crate) task: HttpTask,
    pub(crate) on_chunk: Option<Handler>,
    pub(crate) callback: Option<Handler>,
    pub(crate) handle: Rc<HttpHandleState>,
    pub(crate) url: String,
    pub(crate) json: JsonKinds,
}

struct HttpHandleToken {
    state: Rc<HttpHandleState>,
}

/// Installs `morf.http`.
pub(crate) fn install_http_api<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
    morf: Table<'gc>,
    json: JsonKinds,
) {
    let http = Table::new(&ctx);

    let handle_cancel = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let handle: UserRef<HttpHandleToken> = stack.consume(ctx)?;
        // The entry is dropped at the next poll, which drops the task and
        // stops the worker; the callback is never run from here on.
        stack.replace(ctx, handle.state.cancel());
        Ok(CallbackReturn::Return)
    });
    let handle_done = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let handle: UserRef<HttpHandleToken> = stack.consume(ctx)?;
        stack.replace(ctx, handle.state.done.get());
        Ok(CallbackReturn::Return)
    });
    let methods = Table::new(&ctx);
    methods.set_field(ctx, "cancel", handle_cancel);
    methods.set_field(ctx, "done", handle_done);
    let metatable = Table::new(&ctx);
    metatable.set_field(ctx, "__index", methods);
    let metatable = ctx.stash(metatable);

    let gate_state = Rc::clone(&state);
    let start = Rc::new(Starter {
        state,
        json,
        metatable,
    });

    let request_start = Rc::clone(&start);
    let request = gated(
        ctx,
        &gate_state,
        "http",
        "morf.http.request",
        move |ctx, _, mut stack| {
            let options: Table = stack.consume(ctx)?;
            let url = match options.get_value(ctx, "url") {
                LuaValue::String(url) => url.display_lossy().to_string(),
                _ => return Err(HostError("http request url must be a string".into()).into()),
            };
            let mut request = HttpRequest::get(url);
            apply_options(ctx, &mut request, Some(options))?;
            let on_chunk = function_of(options.get_value(ctx, "on_chunk"))?;
            let callback = function_of(options.get_value(ctx, "on_done"))?;
            request.streaming = on_chunk.is_some();
            stack.replace(ctx, request_start.start(ctx, request, on_chunk, callback)?);
            Ok(CallbackReturn::Return)
        },
    );
    http.set_field(ctx, "request", request);

    let get_start = Rc::clone(&start);
    let get = gated(
        ctx,
        &gate_state,
        "http",
        "morf.http.get",
        move |ctx, _, mut stack| {
            let (url, options, callback): (String, LuaValue, LuaValue) = stack.consume(ctx)?;
            let (options, callback) = options_and_callback(ctx, options, callback)?;
            let mut request = HttpRequest::get(url);
            apply_options(ctx, &mut request, options)?;
            let on_chunk = options
                .map(|t| function_of(t.get_value(ctx, "on_chunk")))
                .transpose()?
                .flatten();
            request.streaming = on_chunk.is_some();
            stack.replace(ctx, get_start.start(ctx, request, on_chunk, callback)?);
            Ok(CallbackReturn::Return)
        },
    );
    http.set_field(ctx, "get", get);

    let post = gated(
        ctx,
        &gate_state,
        "http",
        "morf.http.post",
        move |ctx, _, mut stack| {
            let (url, payload, options, callback): (String, LuaValue, LuaValue, LuaValue) =
                stack.consume(ctx)?;
            let (options, callback) = options_and_callback(ctx, options, callback)?;
            let mut request = HttpRequest::get(url);
            request.method = "POST".into();
            match payload {
                LuaValue::Nil => {}
                LuaValue::String(body) => request.body = Some(body.as_bytes().to_vec()),
                payload => set_json_body(ctx, &mut request, payload)?,
            }
            apply_options(ctx, &mut request, options)?;
            let on_chunk = options
                .map(|t| function_of(t.get_value(ctx, "on_chunk")))
                .transpose()?
                .flatten();
            request.streaming = on_chunk.is_some();
            stack.replace(ctx, start.start(ctx, request, on_chunk, callback)?);
            Ok(CallbackReturn::Return)
        },
    );
    http.set_field(ctx, "post", post);

    let query = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let values: Table = stack.consume(ctx)?;
        stack.replace(ctx, encode_query(ctx, values)?);
        Ok(CallbackReturn::Return)
    });
    http.set_field(ctx, "query", query);

    morf.set_field(ctx, "http", http);
}

/// Every entry point ends here: the request is queued, the callback kept
/// alongside it, and the caller gets a handle.
struct Starter {
    state: Rc<StateCell<ReactiveState>>,
    json: JsonKinds,
    metatable: StashedTable,
}

impl Starter {
    fn start<'gc>(
        &self,
        ctx: Context<'gc>,
        request: HttpRequest,
        on_chunk: Option<Closure<'gc>>,
        callback: Option<Closure<'gc>>,
    ) -> Result<UserData<'gc>, HostError> {
        let mut reactive = self.state.borrow_mut();
        reactive.feeds_mut().make_room().map_err(HostError::from)?;
        let on_chunk =
            on_chunk.map(|closure| crate::vm::handler_store::register(ctx.stash(closure)));
        let callback =
            callback.map(|callback| crate::vm::handler_store::register(ctx.stash(callback)));
        let handle = reactive
            .feeds_mut()
            .request(request, on_chunk, callback, self.json.clone());
        let userdata = UserData::new_static(&ctx, HttpHandleToken { state: handle });
        userdata.set_metatable(ctx, Some(ctx.fetch(&self.metatable)));
        Ok(userdata)
    }
}

/// `get(url, callback)` and `get(url, opts, callback)` both read naturally,
/// and so does leaving the callback in `opts.on_done`.
fn options_and_callback<'gc>(
    ctx: Context<'gc>,
    options: LuaValue<'gc>,
    callback: LuaValue<'gc>,
) -> Result<(Option<Table<'gc>>, Option<Closure<'gc>>), HostError> {
    match options {
        LuaValue::Nil => Ok((None, function_of(callback)?)),
        LuaValue::Function(_) => {
            if !matches!(callback, LuaValue::Nil) {
                return Err(HostError("http callback given twice".into()));
            }
            Ok((None, function_of(options)?))
        }
        LuaValue::Table(table) => {
            let callback = match callback {
                LuaValue::Nil => function_of(table.get_value(ctx, "on_done"))?,
                callback => function_of(callback)?,
            };
            Ok((Some(table), callback))
        }
        _ => Err(HostError("http options must be a table".into())),
    }
}

fn function_of(value: LuaValue<'_>) -> Result<Option<Closure<'_>>, HostError> {
    match value {
        LuaValue::Nil => Ok(None),
        LuaValue::Function(Function::Closure(closure)) => Ok(Some(closure)),
        _ => Err(HostError("http callback must be a Lua function".into())),
    }
}

fn apply_options<'gc>(
    ctx: Context<'gc>,
    request: &mut HttpRequest,
    options: Option<Table<'gc>>,
) -> Result<(), HostError> {
    let Some(options) = options else {
        return Ok(());
    };
    match options.get_value(ctx, "headers") {
        LuaValue::Nil => {}
        LuaValue::Table(headers) => {
            for (name, value) in headers.iter(ctx) {
                let LuaValue::String(name) = name else {
                    return Err(HostError("http header names must be strings".into()));
                };
                let value = match value {
                    LuaValue::String(value) => value.display_lossy().to_string(),
                    LuaValue::Integer(value) => value.to_string(),
                    LuaValue::Number(value) => value.to_string(),
                    _ => return Err(HostError("http header values must be strings".into())),
                };
                request
                    .set_header(name.display_lossy().to_string(), value)
                    .map_err(HostError::from)?;
            }
        }
        _ => return Err(HostError("http headers must be a table".into())),
    }
    let body = options.get_value(ctx, "body");
    let json = options.get_value(ctx, "json");
    match (body, json) {
        (LuaValue::Nil, LuaValue::Nil) => {}
        (LuaValue::String(body), LuaValue::Nil) => {
            request.body = Some(body.as_bytes().to_vec());
        }
        (LuaValue::Nil, json) => set_json_body(ctx, request, json)?,
        (LuaValue::String(_), _) => {
            return Err(HostError(
                "http request takes body or json, not both".into(),
            ));
        }
        _ => return Err(HostError("http body must be a string".into())),
    }
    let method = match options.get_value(ctx, "method") {
        LuaValue::Nil => None,
        LuaValue::String(method) => Some(method.display_lossy().to_string()),
        _ => return Err(HostError("http method must be a string".into())),
    };
    request
        .set_method(method.as_deref())
        .map_err(HostError::from)?;
    if let Some(timeout) = positive(ctx, options, "timeout_ms")? {
        request.set_timeout_ms(timeout);
    }
    if let Some(max_bytes) = positive(ctx, options, "max_bytes")? {
        request.set_max_bytes(max_bytes);
    }
    Ok(())
}

fn positive<'gc>(
    ctx: Context<'gc>,
    options: Table<'gc>,
    field: &str,
) -> Result<Option<u64>, HostError> {
    match options.get_value(ctx, field) {
        LuaValue::Nil => Ok(None),
        LuaValue::Integer(value) if value > 0 => Ok(Some(value as u64)),
        LuaValue::Number(value) if value.is_finite() && value >= 1.0 => Ok(Some(value as u64)),
        _ => Err(HostError(format!("http {field} must be a positive number"))),
    }
}

fn set_json_body<'gc>(
    ctx: Context<'gc>,
    request: &mut HttpRequest,
    value: LuaValue<'gc>,
) -> Result<(), HostError> {
    let mut entries = 0;
    let value = lua_to_json(ctx, value, 0, &mut entries).map_err(HostError::from)?;
    let body = serde_json::to_vec(&value).map_err(|error| HostError(error.to_string()))?;
    request.set_json_body(body);
    Ok(())
}

/// `a=1&b=x` from a table (see [`morf_io::encode_query`]). A list value
/// repeats its key, as most APIs expect.
fn encode_query<'gc>(ctx: Context<'gc>, values: Table<'gc>) -> Result<String, HostError> {
    fn scalar(value: LuaValue<'_>) -> Result<Vec<u8>, HostError> {
        match value {
            LuaValue::String(value) => Ok(value.as_bytes().to_vec()),
            LuaValue::Integer(value) => Ok(value.to_string().into_bytes()),
            LuaValue::Number(value) => Ok(value.to_string().into_bytes()),
            LuaValue::Boolean(value) => Ok(value.to_string().into_bytes()),
            _ => Err(HostError("http query values must be scalars".into())),
        }
    }
    let mut pairs = Vec::new();
    for (key, value) in values.iter(ctx) {
        let key = match key {
            LuaValue::String(key) => key.as_bytes().to_vec(),
            LuaValue::Integer(key) => key.to_string().into_bytes(),
            _ => return Err(HostError("http query keys must be strings".into())),
        };
        match value {
            LuaValue::Table(list) => {
                for index in 1..=list.length(&ctx) {
                    pairs.push((key.clone(), scalar(list.get_value(ctx, index))?));
                }
            }
            value => pairs.push((key, scalar(value)?)),
        }
    }
    Ok(morf_io::encode_query(pairs))
}

/// Delivers one streamed response chunk to its Lua `on_chunk(bytes)` handler.
pub(crate) fn execute_http_chunk(
    ctx: Context<'_>,
    closure: &Handler,
    bytes: &[u8],
    limits: Limits,
) -> Result<(), String> {
    let chunk = LuaValue::String(ctx.intern(bytes));
    let executor = Executor::start(
        ctx,
        ctx.fetch(&crate::vm::handler_store::stashed(closure)?)
            .into(),
        Variadic(vec![chunk]),
    );
    drive_executor(ctx, executor, limits, limits.effect_fuel, "handler")?;
    match executor.take_result::<()>(ctx) {
        Ok(Ok(())) => Ok(()),
        Ok(Err(error)) => Err(error.to_string()),
        Err(error) => Err(error.to_string()),
    }
}

/// Hands one answer to the callback that asked for it, as a response table.
pub(crate) fn execute_http_handler(
    ctx: Context<'_>,
    closure: &Handler,
    outcome: Result<HttpResponse, morf_io::Error>,
    url: &str,
    json: &JsonKinds,
    limits: Limits,
) -> Result<(), String> {
    let response = Table::new(&ctx);
    let headers = Table::new(&ctx);
    let body = match outcome {
        Ok(answer) => {
            response.set_field(ctx, "ok", (200..300).contains(&answer.status));
            response.set_field(ctx, "status", i64::from(answer.status));
            response.set_field(ctx, "url", answer.url.as_str());
            for (name, value) in &answer.headers {
                headers
                    .set(
                        ctx,
                        ctx.intern(name.as_bytes()),
                        ctx.intern(value.as_bytes()),
                    )
                    .map_err(|error| error.to_string())?;
            }
            ctx.intern(&answer.body)
        }
        Err(error) => {
            response.set_field(ctx, "ok", false);
            response.set_field(ctx, "status", 0i64);
            response.set_field(ctx, "url", url);
            response.set_field(ctx, "error", error.message());
            response.set_field(ctx, "error_kind", error.kind().name());
            ctx.intern(b"")
        }
    };
    response.set_field(ctx, "headers", headers);
    response.set_field(ctx, "body", body);
    let root = (
        body,
        ctx.fetch(&json.array),
        ctx.fetch(&json.object),
        ctx.fetch(&json.null),
    );
    let decode = Callback::from_fn_with(
        &ctx,
        root,
        |&(body, array, object, null), ctx, _, mut stack| {
            let decoded = serde_json::from_slice::<serde_json::Value>(body.as_bytes())
                .map_err(|error| error.to_string())
                .and_then(|value| {
                    let mut entries = 0;
                    json_to_lua(ctx, &value, array, object, null, 0, &mut entries)
                });
            match decoded {
                Ok(value) => stack.replace(ctx, value),
                Err(error) => stack.replace(ctx, (LuaValue::Nil, error.as_str())),
            }
            Ok(CallbackReturn::Return)
        },
    );
    response.set_field(ctx, "json", decode);
    let executor = Executor::start(
        ctx,
        ctx.fetch(&crate::vm::handler_store::stashed(closure)?)
            .into(),
        Variadic(vec![LuaValue::Table(response)]),
    );
    drive_executor(ctx, executor, limits, limits.effect_fuel, "handler")?;
    match executor.take_result::<()>(ctx) {
        Ok(Ok(())) => Ok(()),
        Ok(Err(error)) => Err(error.to_string()),
        Err(error) => Err(error.to_string()),
    }
}
