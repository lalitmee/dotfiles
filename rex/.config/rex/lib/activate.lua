-- Switches the Rex app to a window after it is created.
--
-- Creating a window only sets the session's active_window_id on the server. The
-- app keeps showing the tab it already had until a client action tells it to
-- switch, so every creation path has to call M.select afterwards.
local M = {}

-- scripts/sesh/activate.sh mirrors this schedule for the CLI paths.
M.RETRY_DELAYS_MS = { 0, 150, 150 }

-- session.new_layer reports the layer and its blocks, not the window, so a
-- floating pane has to look its window up.
local function active_window(session_id)
    local ok, view = pcall(rex.call, "session.view", { session_id = session_id })
    if ok and view then
        return view.active_window_id
    end
    return nil
end

local function pause(ms)
    if ms > 0 then
        pcall(rex.exec, { "sleep", string.format("%.3f", ms / 1000) })
    end
end

local function warn(message)
    if rex.log then
        pcall(rex.log, "warn", "activate: " .. message)
    end
end

-- The client has no such method, so no retry can help; fall back to queue.
local function unsupported(err)
    return err:find("not_supported", 1, true) ~= nil
        or err:find("unknown method", 1, true) ~= nil
        or err:find("method_not_found", 1, true) ~= nil
end

-- Failures that a second attempt may not hit: the app refused because it was
-- busy, the client was reconnecting, or the answer did not arrive in time.
-- Selecting the same window twice changes nothing, so retrying is safe.
local function transient(err)
    for _, code in ipairs({ "refused", "timeout", "client_unavailable" }) do
        if err:find(code, 1, true) then
            return true
        end
    end
    return false
end

-- perform answers once the app has acted, so a result means the switch happened.
-- Older clients and older servers may not have it at all.
local function perform(client, session_id, window_id)
    local call = rex.client and rex.client.perform
    if not call then
        return false, "not_supported"
    end
    local ok, res, err = pcall(call, {
        client_id = client,
        action = "session.select",
        args = { session_id = session_id, window_id = window_id },
        session_id = session_id,
        origin = "api",
    })
    if not ok then
        return false, tostring(res)
    end
    if res then
        return true
    end
    return false, tostring(err or "")
end

-- Defer local action selection until run returns; also supports older clients.
local function queue(session_id, window_id)
    local call = rex.client and rex.client.queue
    if not call then
        return false
    end
    local ok = pcall(call, "session.select", { session_id = session_id, window_id = window_id })
    return ok
end

-- Makes session_id/window_id what the app shows. window_id is a refinement: a
-- session switch on its own still puts the person in the right session, so a
-- missing window is not a failure. Never raises: a switch that fails must not
-- turn a window that was created into a reported failure.
function M.select(ctx, session_id, window_id)
    if not session_id then
        return false, "no session_id"
    end
    if not window_id then
        window_id = active_window(session_id)
    end

    local client = ctx and ctx.client_id or nil
    -- Rune defers client requests during key/palette actions, so awaiting one deadlocks.
    local interactive = ctx and (ctx.origin == "key" or ctx.origin == "palette")
    if client and not interactive then
        local fallback, last
        for _, delay in ipairs(M.RETRY_DELAYS_MS) do
            pause(delay)
            local ok, err = perform(client, session_id, window_id)
            if ok then
                return true
            end
            last = err
            -- A client that cannot perform never will: fall back to queue.
            if unsupported(err) then
                fallback = true
                break
            end
            -- Only failures a second attempt may not hit are worth repeating.
            -- Anything else fails the same way, so report it instead.
            if not transient(err) then
                warn("could not switch to " .. session_id .. ": " .. err)
                return false, err
            end
        end
        if not fallback then
            -- The client can perform but kept failing, so queueing would only
            -- hide the problem.
            warn("could not switch to " .. session_id .. ": " .. tostring(last))
            return false, last
        end
    end

    if queue(session_id, window_id) then
        return true
    end

    warn("could not show " .. session_id .. " in the app")
    return false, "could not switch the client"
end

return M
