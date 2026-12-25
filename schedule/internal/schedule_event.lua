local time = require("schedule.internal.schedule_time")
local state = require("schedule.internal.schedule_state")
local lifecycle = require("schedule.internal.schedule_lifecycle")
local processor = require("schedule.internal.schedule_processor")
local conditions = require("schedule.internal.schedule_conditions")


---@class schedule.event
---@field state schedule.event.state
local M = {}
local METATABLE = { __index = M }


---Create event instance
---@param event_state schedule.event.state
---@return schedule.event event Event instance
function M.create(event_state)
	return setmetatable({ state = event_state }, METATABLE)
end


---Check if value is an event
---@param value any
---@return boolean is_event True if value is an schedule event
function M.is_event(value)
	return type(value) == "table" and getmetatable(value) == METATABLE
end


---Get event ID
---@return string id Event ID
function M:get_id()
	return self.state.event_id
end


---Get event status
---@return string status Event status ("pending", "active", "completed", etc.)
function M:get_status()
	return self.state.status or "pending"
end


---Get time left until event ends
---@return number time_left Returns -1 for infinity events, 0 for completed events, or remaining seconds
function M:get_time_left()
	local status = self:get_status()
	local current_time = time.get_time()

	if self.state.infinity and status == "active" then
		return -1
	end

	if status == "completed" then
		if not self.state.end_time then
			return 0
		end
		return math.max(0, self.state.end_time - current_time)
	end

	if status == "pending" then
		if self.state.infinity then
			return -1
		end
		if self.state.end_time and self.state.start_time then
			return math.max(0, self.state.end_time - self.state.start_time)
		end
		return 0
	end

	if status == "active" then
		if not self.state.end_time then
			return -1
		end
		return math.max(0, self.state.end_time - current_time)
	end

	if status == "paused" then
		if self.state.infinity then
			return -1
		end
		if not self.state.end_time then
			return 0
		end
		-- A paused event does not consume its remaining time
		local paused_at = self.state.last_update_time or current_time
		return math.max(0, self.state.end_time - paused_at)
	end

	return 0
end


---Get time until event starts
---@return number time_to_start Time in seconds until event starts
function M:get_time_to_start()
	local status = self:get_status()
	local current_time = time.get_time()

	if status == "completed" then
		return 0
	end

	if status == "pending" or status == "active" then
		if not self.state.start_time then
			return 0
		end
		return math.max(0, self.state.start_time - current_time)
	end

	return 0
end


---Get event progress
---@return number progress Progress value between 0 and 1
function M:get_progress()
	local status = self:get_status()
	local current_time = time.get_time()

	if status == "completed" then
		return 1
	end

	if status == "pending" then
		return 0
	end

	if status == "active" or status == "paused" then
		if self.state.infinity or not self.state.end_time then
			return 0
		end
		if not self.state.start_time then
			return 0
		end
		local duration = self.state.end_time - self.state.start_time
		if duration <= 0 then
			return 1
		end

		-- A paused event is frozen at the moment it was paused
		local elapsed_until = status == "paused" and (self.state.last_update_time or current_time) or current_time
		local elapsed = elapsed_until - self.state.start_time
		return math.max(0, math.min(1, elapsed / duration))
	end

	return 0
end


---Get event payload. When none was set, stores and returns `{}`. Otherwise returns the value passed to `:payload()`.
---@return any payload Event payload data
function M:get_payload()
	return processor._normalize_payload(self.state)
end


---Get event category
---@return string|nil category Event category or nil
function M:get_category()
	return self.state.category
end


---Get event start time
---@return number|nil start_time Event start time in seconds or nil
function M:get_start_time()
	return self.state.start_time
end


---Get when a pending event starts by its schedule, without looking at conditions.
---Use it to prepare the event content ahead of time. A value at or below `schedule.get_time()` means
---the start time has come and the event waits for its conditions, see `get_failed_conditions()`.
---Returns the stored start time, so call it after `update()`: a cyclic occurrence that has already
---closed is moved to the next one by the next `update()`. Does not change the state.
---@return number|nil start_time Expected start in seconds, or nil when the event is not pending or the start
---is not known yet (an event chained after another one gets its start when the parent ends)
function M:get_expected_start_time()
	if self:get_status() ~= "pending" then
		return nil
	end

	return self.state.start_time
end


---Get the event conditions that fail right now, in declaration order.
---Checks every condition, does not apply `abort_on_fail` and does not change the state.
---An unregistered condition counts as failed. Works for any status. `data` is not a copy, do not change it.
---@return schedule.condition_data[] failed_conditions `{ name, data }` entries, empty when all pass or there are none
function M:get_failed_conditions()
	return conditions.get_failed_conditions(self.state)
end


---Get event end time
---@return number|nil end_time Event end time in seconds, or nil for infinity events and events that have no end yet
function M:get_end_time()
	return self.state.end_time
end


---Get how many times the event has been activated by its cycle.
---With `start_at` + `every` (default `anchor = "start"`), this is the occurrence index on the calendar
---grid (0 for the first window), including occurrences skipped by `min_time` or `skip_missed`.
---Otherwise this is how many times the cycle actually started: 0 on the first run, then 1, 2, ...
---`anchor = "end"` spaces occurrences by duration + seconds, so it counts starts even with `start_at`.
---@return number cycle_count Calendar index with `start_at` + `every`; otherwise actual cycle starts, 0 for the first run
function M:get_cycle_count()
	return self.state.cycle_count or 0
end


---Check if the event is currently active
---@return boolean is_active True if the event status is "active"
function M:is_active()
	return self:get_status() == "active"
end


---Force finish this event. Sets status to "completed" and triggers lifecycle callbacks.
---Works on active, pending, paused, or any other status. If event is pending, it will be started first.
---A cyclic event waits for its next occurrence, also after the state is restored: the finished one does not start again.
---@return boolean success True if event was finished
function M:finish()
	local event_id = self.state.event_id
	if not event_id then
		return false
	end

	local event_state = state.get_event_state(event_id)
	if not event_state then
		return false
	end
	local current_time = time.get_time()

	if event_state.status ~= "active" then
		if not event_state.start_time then
			event_state.start_time = current_time
		end
		event_state.status = "active"

		local start_event_data = processor._create_event_data(event_id, event_state)
		lifecycle.on_start(event_id, start_event_data)
		lifecycle.on_enabled(event_id, start_event_data)
	end

	event_state.status = "completed"
	event_state.last_update_time = current_time
	event_state.start_time = event_state.start_time or current_time
	event_state.end_time = event_state.end_time or current_time
	self.state = event_state

	local event_data = processor._create_event_data(event_id, event_state)
	lifecycle.on_end(event_id, event_data)
	lifecycle.on_disabled(event_id, event_data)

	return true
end


---Force start this event. Sets status to "active" and triggers lifecycle callbacks.
---Works on pending, cancelled, aborted, failed, or paused events.
---@return boolean success True if event was started
function M:start()
	local event_id = self.state.event_id
	if not event_id then
		return false
	end

	local event_state = state.get_event_state(event_id)
	if not event_state then
		return false
	end

	if event_state.status == "active" or event_state.status == "completed" then
		return false
	end

	local current_time = time.get_time()
	local occurrence_start = event_state.start_time
	if not occurrence_start then
		occurrence_start = current_time
		event_state.start_time = current_time
	end

	event_state.status = "active"
	event_state.last_update_time = current_time
	if event_state.infinity then
		event_state.end_time = nil
	else
		local actual_start, run_end = processor._run_times(event_state, occurrence_start, current_time)
		event_state.start_time = actual_start
		event_state.end_time = run_end
	end
	if event_state.cycle then
		event_state.next_cycle_time = processor._following_cycle(event_state, occurrence_start)
	end

	self.state = event_state

	local event_data = processor._create_event_data(event_id, event_state)
	lifecycle.on_start(event_id, event_data)
	lifecycle.on_enabled(event_id, event_data)

	return true
end


---Cancel this event. Sets status to "cancelled".
---Works on any status except "completed". A cancelled event is terminal: the update loop
---will not revive it, use `start()` to run it again.
---@return boolean success True if event was cancelled
function M:cancel()
	local event_id = self.state.event_id
	if not event_id then
		return false
	end

	local event_state = state.get_event_state(event_id)
	if not event_state then
		return false
	end

	if event_state.status == "completed" then
		return false
	end

	local was_active = event_state.status == "active"
	event_state.status = "cancelled"
	event_state.last_update_time = time.get_time()
	self.state = event_state

	-- An active event was visible to the game, so it has to be switched off as well
	if was_active then
		lifecycle.on_disabled(event_id, processor._create_event_data(event_id, event_state))
	end

	return true
end


---Pause this event. Sets status to "paused" and preserves current state.
---Only works on active events.
---@return boolean success True if event was paused
function M:pause()
	local event_id = self.state.event_id
	if not event_id then
		return false
	end

	local event_state = state.get_event_state(event_id)
	if not event_state then
		return false
	end

	if event_state.status ~= "active" then
		return false
	end

	event_state.status = "paused"
	event_state.last_update_time = time.get_time()
	self.state = event_state

	lifecycle.on_disabled(event_id, processor._create_event_data(event_id, event_state))

	return true
end


---Resume this paused event. Sets status back to "active".
---Only works on paused events.
---For events with relative duration and no `end_at`, extends end_time by the pause duration.
---@return boolean success True if event was resumed
function M:resume()
	local event_id = self.state.event_id
	if not event_id then
		return false
	end

	local event_state = state.get_event_state(event_id)
	if not event_state then
		return false
	end

	if event_state.status ~= "paused" then
		return false
	end

	local current_time = time.get_time()
	local pause_start_time = event_state.last_update_time

	local pause_duration = 0
	if pause_start_time then
		pause_duration = current_time - pause_start_time
	end

	-- Extend end_time by pause duration for events with relative duration, not end_at
	if pause_duration > 0 and event_state.duration and not event_state.end_at and event_state.end_time and not event_state.infinity then
		event_state.end_time = event_state.end_time + pause_duration
	end

	event_state.status = "active"
	event_state.last_update_time = current_time
	self.state = event_state

	lifecycle.on_enabled(event_id, processor._create_event_data(event_id, event_state))

	return true
end


return M

