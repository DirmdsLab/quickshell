return function(modifier)
    local nativeDrag = hl.dsp.window.drag()
    local pressed = false
    local address
    local lastX, lastY
    local tracking

    local function send(phase, cursor)
        hl.dispatch(hl.dsp.event(string.format("uwu-workspace-drag,%s,%s,%.3f,%.3f",
            phase, address, cursor.x, cursor.y)))
    end

    local function trackCursor()
        local cursor = hl.get_cursor_pos()
        if address and cursor and (cursor.x ~= lastX or cursor.y ~= lastY) then
            lastX, lastY = cursor.x, cursor.y
            send("move", cursor)
        end
    end

    local function stopTracking()
        address = nil
        if tracking then
            tracking:set_enabled(false)
        end
    end

    hl.on("input.keyboard.key", function(keycode, _, state)
        -- The compositor event uses XKB keycodes (evdev Escape + 8).
        if address and keycode == 9 and state == 1 then
            send("cancel", { x = lastX, y = lastY })
            stopTracking()
        end
    end)

    -- The native dispatcher requests a callback for the matching button release.
    hl.bind(modifier .. " + mouse:272", function()
        local cursor = hl.get_cursor_pos()
        local result = hl.dispatch(nativeDrag)
        pressed = not pressed

        if pressed then
            -- Native drag focuses the window under the pointer before returning.
            local window = hl.get_active_window()
            if cursor and window and result.ok and not result.pass_event then
                address = window.address
                lastX, lastY = cursor.x, cursor.y
                send("begin", cursor)
                if tracking then
                    tracking:set_enabled(true)
                else
                    tracking = hl.timer(trackCursor, { timeout = 20, type = "repeat" })
                end
            end
        else
            if address and cursor then
                send("end", cursor)
            end
            stopTracking()
        end

        return result
    end, { mouse = true })
end
