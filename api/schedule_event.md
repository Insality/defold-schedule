# schedule.event API

> at /schedule/internal/schedule_event.lua

## Functions

- [create](#create)
- [is_event](#is_event)
- [get_id](#get_id)
- [get_status](#get_status)
- [get_time_left](#get_time_left)
- [get_time_to_start](#get_time_to_start)
- [get_progress](#get_progress)
- [get_payload](#get_payload)
- [get_category](#get_category)
- [get_expected_start_time](#get_expected_start_time)
- [get_failed_conditions](#get_failed_conditions)
- [get_start_time](#get_start_time)
- [get_end_time](#get_end_time)
- [get_cycle_count](#get_cycle_count)
- [is_active](#is_active)
- [finish](#finish)
- [start](#start)
- [cancel](#cancel)
- [pause](#pause)
- [resume](#resume)
## Fields

- [state](#state)



### create

---
```lua
event.create(event_state)
```

Create event instance

- **Parameters:**
	- `event_state` *(schedule.event.state)*:

- **Returns:**
	- `event` *(schedule.event)*: Event instance

### is_event

---
```lua
event.is_event([value])
```

Check if value is an event

- **Parameters:**
	- `[value]` *(any)*:

- **Returns:**
	- `is_event` *(boolean)*: True if value is an schedule event

### get_id

---
```lua
event:get_id()
```

Get event ID

- **Returns:**
	- `id` *(string)*: Event ID

### get_status

---
```lua
event:get_status()
```

Get event status

- **Returns:**
	- `status` *(string)*: Event status ("pending", "active", "completed", etc.)

### get_time_left

---
```lua
event:get_time_left()
```

Get time left until the **run** ends. A paused event keeps the time it had when it was paused.
For clip events this is the leftover window; for exceed it is `now + duration` from join.
See [timing](timing.md).

- **Returns:**
	- `time_left` *(number)*: Returns -1 for infinity events, 0 for completed events, or remaining seconds

### get_time_to_start

---
```lua
event:get_time_to_start()
```

Get time until event starts

- **Returns:**
	- `time_to_start` *(number)*: Time in seconds until event starts

### get_progress

---
```lua
event:get_progress()
```

Get event progress

- **Returns:**
	- `progress` *(number)*: Progress value between 0 and 1

### get_payload

---
```lua
event:get_payload()
```

Get event payload. When none was set, stores and returns `{}`. Otherwise returns the value passed to `:payload()`.

- **Returns:**
	- `payload` *(any)*: Event payload data

### get_category

---
```lua
event:get_category()
```

Get event category

- **Returns:**
	- `category` *(string|nil)*: Event category or nil

### get_expected_start_time

---
```lua
event:get_expected_start_time()
```

Get when a pending event starts by its schedule, without looking at conditions.
Use it to prepare the event content ahead of time. A value at or below `schedule.get_time()` means
the start time has come and the event waits for its conditions, see `get_failed_conditions()`.
Returns the stored start time, so call it after `update()`: a cyclic occurrence that has already
closed is moved to the next one by the next `update()`. Does not change the state.

- **Returns:**
	- `start_time` *(number|nil)*: Expected start in seconds, or nil when the event is not pending or the start
is not known yet (an event chained after another one gets its start when the parent ends)

### get_failed_conditions

---
```lua
event:get_failed_conditions()
```

Get the event conditions that fail right now, in declaration order.
Checks every condition, does not apply `abort_on_fail` and does not change the state.
An unregistered condition counts as failed. Works for any status. `data` is not a copy, do not change it.

- **Returns:**
	- `failed_conditions` *(schedule.condition_data[])*: `{ name, data }` entries, empty when all pass or there are none

### get_start_time

---
```lua
event:get_start_time()
```

Get event start time. Clip: the occurrence. Exceed: when this run actually started (`now` at join).

- **Returns:**
	- `start_time` *(number|nil)*: Event start time in seconds or nil

### get_end_time

---
```lua
event:get_end_time()
```

Get event end time. Clip: the join/run window end. Exceed: `start + duration` of this run (may pass `end_at`).
See [timing](timing.md).

- **Returns:**
	- `end_time` *(number|nil)*: Event end time in seconds, or nil for infinity events and events that have no end yet

### get_cycle_count

---
```lua
event:get_cycle_count()
```

Get how many times the event has been activated by its cycle.
With `start_at` + `every` (default `anchor = "start"`), this is the occurrence index on the calendar
grid (0 for the first window), including occurrences skipped by `min_time` or `skip_missed`.
Otherwise this is how many times the cycle actually started: 0 on the first run, then 1, 2, ...
`anchor = "end"` spaces occurrences by duration + seconds, so it counts starts even with `start_at`.

- **Returns:**
	- `cycle_count` *(number)*: Calendar occurrence index with `start_at` + `every`; otherwise the number of actual cycle starts, 0 for the first run

### is_active

---
```lua
event:is_active()
```

Check if the event is currently active

- **Returns:**
	- `is_active` *(boolean)*: True if the event status is "active"

### finish

---
```lua
event:finish()
```

Force finish this event. Sets status to "completed" and triggers lifecycle callbacks.
Works on active, pending, paused, or any other status. If event is pending, it will be started first.
A cyclic event waits for its next occurrence, also after the state is restored: the finished one does not start again.

- **Returns:**
	- `success` *(boolean)*: True if event was finished

### start

---
```lua
event:start()
```

Force start this event. Sets status to "active" and triggers lifecycle callbacks.
Works on pending, cancelled, aborted, failed, or paused events.

- **Returns:**
	- `success` *(boolean)*: True if event was started

### cancel

---
```lua
event:cancel()
```

Cancel this event. Sets status to "cancelled".
Works on any status except "completed". A cancelled event is terminal: the update loop
will not revive it, use `start()` to run it again. Cancelling an active event triggers `on_disabled`.

- **Returns:**
	- `success` *(boolean)*: True if event was cancelled

### pause

---
```lua
event:pause()
```

Pause this event. Sets status to "paused" and preserves current state.
Only works on active events.

- **Returns:**
	- `success` *(boolean)*: True if event was paused

### resume

---
```lua
event:resume()
```

Resume this paused event. Sets status back to "active".
Only works on paused events.
For events with relative duration and no `end_at`, extends end_time by the pause duration.

- **Returns:**
	- `success` *(boolean)*: True if event was resumed


## Fields
<a name="state"></a>
- **state** (_schedule.event.state_)

