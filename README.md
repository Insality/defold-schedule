![](media/schedule_logo.png)

[![GitHub release (latest by date)](https://img.shields.io/github/v/tag/insality/defold-schedule?style=for-the-badge&label=Release)](https://github.com/Insality/defold-schedule/tags)
[![GitHub Workflow Status](https://img.shields.io/github/actions/workflow/status/insality/defold-schedule/ci_workflow.yml?style=for-the-badge)](https://github.com/Insality/defold-schedule/actions)
[![codecov](https://img.shields.io/codecov/c/github/Insality/defold-schedule?style=for-the-badge)](https://codecov.io/gh/Insality/defold-schedule)

[![Github-sponsors](https://img.shields.io/badge/sponsor-30363D?style=for-the-badge&logo=GitHub-Sponsors&logoColor=#EA4AAA)](https://github.com/sponsors/insality) [![Ko-Fi](https://img.shields.io/badge/Ko--fi-F16061?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/insality) [![BuyMeACoffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ffdd00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://www.buymeacoffee.com/insality)

# Disclaimer

This library is still in development and the API is subject to change.


# Defold Schedule

**Schedule** is a time-based scheduling library for **Defold**.
It provides **timers** and **events with duration** that work offline, are fully persistent.

The library is designed to cover casual game needs such as crafting, cooldowns, LiveOps events, offers, and offline progression.


## Features

- One-shot timers (fire once in the future)
- Events with duration (`start` / `end`)
- Offline progression and deterministic catch-up
- Recurring events: interval, weekly, monthly and yearly cycles
- Event chaining (start after another event completes)
- Query status, remaining time and progress by ID at any time
- Categories for filtering and grouping
- Custom conditions (tokens, progression, etc.)
- Payload support
- Declarative builder API
- Serializable state, pluggable time source (device clock or server time)

> **Time is always UTC.** Timestamps are Unix seconds and ISO strings like `"2026-01-01T00:00:00"`
> are parsed as UTC, there is no local time zone conversion.


## Setup

### [Dependency](https://www.defold.com/manuals/libraries/)

Open your `game.project` file and add the following line to the dependencies field under the project section:


**[Defold Event](https://github.com/Insality/defold-event)**

```
https://github.com/Insality/defold-event/archive/refs/tags/20.zip
```

**[Defold Schedule](https://github.com/Insality/defold-schedule/archive/refs/tags/8.zip)**

```
https://github.com/Insality/defold-schedule/archive/refs/tags/8.zip
```


### Library Size

> **Note:** The library size is calculated based on the build report per platform
> Schedule module will be included in the build only if you use it.

| Platform         | Size          |
| ---------------- | ------------- |
| HTML5            | **14.71 KB**   |
| Desktop / Mobile | **23.87 KB**   |


## API Reference

### Quick API Reference

```lua
local schedule = require("schedule.schedule")

-- State
schedule.reset_state()
schedule.get_state()
schedule.set_state(new_state)

schedule.update()

-- Events
schedule.event([id]) -- Returns a builder, see below
schedule.get(event_id) -- Returns an event object
schedule.get_event_state(event_id) -- Returns the raw state table
schedule.get_expected_start_time(event_id) -- When a pending event starts by its schedule
schedule.get_failed_conditions(event_id) -- Conditions that fail right now
schedule.filter([category], [status])
schedule.remove(event_id)
schedule.clear([category], [status])

-- Conditions
schedule.register_condition(name, [evaluator])
schedule.check_condition(name, [data]) -- Evaluate one registered condition right now

-- Time source, use it to run the schedule on server time
schedule.set_time_function([callback])
schedule.get_time()

schedule.set_logger([logger_instance])

-- Time constants
schedule.SECOND
schedule.MINUTE
schedule.HOUR
schedule.DAY
schedule.WEEK

-- Global event subscription queue
schedule.on_event -- queue<schedule.lifecycle.event_data>
```

An event object returned by `schedule.get()` or `:save()`:

```lua
local event = schedule.get(event_id)

event:get_id()
event:get_status() -- "pending", "active", "completed", "cancelled", "aborted", "paused"
event:is_active()
event:get_time_left()
event:get_time_to_start()
event:get_progress()
event:get_start_time()
event:get_end_time()
event:get_expected_start_time()
event:get_failed_conditions()
event:get_cycle_count()
event:get_category()
event:get_payload()

event:start()
event:pause()
event:resume()
event:finish()
event:cancel()
```

```lua
local schedule = require("schedule.schedule")

schedule.event()
	:category(category_name)
	:payload(payload)
	-- When to start, choose one of the following
	:after(time)
	:start_at(time) -- Unix seconds or ISO (YYYY-MM-DDTHH:MM:SS)
	-- Note: Weekly and yearly cycles can work without start_at - they compute next occurrence from now
	-- When to end: duration, end_at, both (clip), or infinity
	:duration(time)
	:duration(time, { exceed_end_time = true }) -- run N seconds from join; may pass the join window
	:end_at(time)
	:infinity() -- Works until manual cancellation
	:min_time(time) -- Do not start if the join window leftover is too short; cyclic events skip to the next occurrence
	:priority(number) -- Start order within one update(), higher goes first. Default 10
	:runtime_config() -- Keep the rules in memory only, the save gets status, times, category and payload
	-- Conditions
	:condition(condition_name, data)
	:abort_on_fail() -- Abort event when conditions fail
	-- Repeat
	:cycle("every", { seconds = 60, anchor = "start|end", skip_missed = true })
	:cycle("weekly", { weekdays = {"sun"}, time = "HH:MM", skip_missed = true })
	:cycle("monthly", { day = 1..31, time = "HH:MM", skip_missed = true })
	:cycle("yearly", { month = 1..12, day = 1..31, time = "HH:MM", skip_missed = true })
	:catch_up(true|false) -- Replay a fully missed window / missed cycles. Default: false with a duration, true without
	-- Lifecycle callbacks, all receive { event_id, category, payload, status, start_time, end_time }
	:on_start(callback) -- Event activated
	:on_enabled(callback) -- Event became active, also on state restore and on catch-up
	:on_disabled(callback) -- Event stopped being active
	:on_end(callback) -- Event completed
	:on_fail(callback) -- Conditions failed with abort_on_fail
	-- Complete
	:save() -- Returns the event object
```

Statuses: an event goes `pending` to `active` to `completed`. `cancelled` and `aborted` are terminal,
the update loop never revives them, use `event:start()` to run such an event anyway.
Re-declaring an event with the same id keeps the stored `start_time` / `end_time` of the current
occurrence, even when `start_at` is set. To change the calendar, `remove()` it and create it again.

For detailed API documentation, please refer to:
- [Timing: join window, run, clip, exceed](api/timing.md)
- [API Reference](api/schedule_api.md)
- [Event Builder API](api/schedule_event_builder.md)
- [Event API](api/schedule_event.md)


## Know the event start ahead of time

Download the event content (windows, packs) before the event starts. `get_expected_start_time()` tells
when a pending event starts by its schedule, `get_failed_conditions()` tells which conditions hold it back.
Both only read: no state changes, no lifecycle callbacks, no `abort_on_fail`.

```lua
local function check_event(event_id)
	local start_time = schedule.get_expected_start_time(event_id)
	if not start_time then
		return -- Not pending, or the start is not known yet
	end

	if start_time > schedule.get_time() then
		-- Start is ahead, there is time to prepare
		download_content(event_id, start_time - schedule.get_time())
		return
	end

	-- Start time has come, the event waits for its conditions
	for _, condition in ipairs(schedule.get_failed_conditions(event_id)) do
		print("Waiting for", condition.name, condition.data)
	end
end
```

The same is available on the event object: `schedule.get(id):get_expected_start_time()` and
`schedule.get(id):get_failed_conditions()`.

- The value is read from the state, so call these after `update()`. A cyclic occurrence that closed
  while the event waited for its conditions keeps its old start time until the next `update()` moves
  it to the next occurrence. Right after `set_state()` call `update()` first as well.
- An event chained with `:after("other_event")` has no start time until the parent ends, the result is `nil` until then.
- `get_failed_conditions()` checks every condition in declaration order, not only the first failed one.
  An unregistered condition counts as failed. The returned `data` is the value the event was declared
  with, not a copy: read it, do not change it. Your evaluators are called, keep them free of side effects.

## Persistence

The schedule keeps all its data in one serializable table. Save it with your save system and restore it
on load, **before** you declare your events:

```lua
local saver = require("saver.saver")
local schedule = require("schedule.schedule")

function init(self)
	saver.init()
	saver.bind_save_state("schedule", schedule.get_state())

	-- Declare your events after the state is restored.
	-- Re-declaring an event with the same id keeps its stored timings (including start_at
	-- occurrences) and re-attaches the callbacks
	schedule.event("craft_sword")
		:category("craft")
		:after(schedule.HOUR)
		:on_end(function(event_data) give_item("sword") end)
		:save()

	timer.delay(1, true, function()
		schedule.update()
	end)
end
```

Lifecycle callbacks are functions, so they can not be serialized. Declaring your events on every game start
is the intended flow: stored timings, status and cycle counters are kept, only the callbacks are re-attached.

To keep the rules out of the save file (a LiveOps calendar shows the whole plan), declare the event with
`:runtime_config()`. Its state keeps only the status, times, cycle progress, category and payload, the rules
live in memory. Such an event must be declared on every game start before the first `update()`: a loaded
state without its declaration still ends an active run by its saved `end_time`, but a pending event starts
without its conditions and gets no end time, and cycles, chaining and catch-up stop. Declaring it again also drops the rules an older save still has in its state.

Completed one-shot events stay in the state until you remove them. Drop the ones you no longer need with
`schedule.remove(event_id)` or `schedule.clear(category, "completed")` to keep the save file small.


## Use Cases

Read the [Use Cases](USE_CASES.md) file for worked examples: crafting timers and building queues,
cooldowns, energy regeneration, LiveOps windows, daily rewards, offers with conditions and event chaining.
Join window vs run, clip vs exceed: [timing](api/timing.md).

It starts with the two ways to use the schedule - **pull** (keep the event id and query it) and
**push** (attach callbacks and let the schedule call you) - and when to pick which.


## Changelog

<details>

### **V1**
- Initial Release

### **V2**
- Tests, refactor, docs, annotations

### **V3**
- Cyclic `min_time` skips the occurrence instead of cancelling the event
- Re-declaring an event with `start_at` keeps the stored occurrence timings
- `catch_up(false)` does not replay a fully missed window
- Default `payload` to `{}`; a legacy nil payload is written back into state once
- Cyclic `start_at` + `every` (anchor `start`) uses the calendar occurrence as `cycle_count`
- Pending cyclic `start_at` lands a stale future `start_time` on the current or next occurrence
- `duration` + `end_at` clip to `min(start + duration, end_at)`
- `:duration(n, { exceed_end_time = true })`: join the slot / until `end_at`, run `n` seconds from join
- After an exceed run, the next open slot starts when free (it is not burned)
- `skip_missed` jumps to the current or next window; it does not activate missed occurrences

### **V4**
- `schedule.check_condition(name, data)` evaluates a registered condition on demand, outside of any event
- `:priority(n)` sets the start order inside one `update()`, higher goes first, default 10
- Events are processed in a deterministic order, the hash order of the state table no longer decides
  who starts first when several events become available in the same update. Equal priorities go by
  event id, the order is cached until an event is added or removed

### **V5**
- `schedule.get_expected_start_time(id)` and `event:get_expected_start_time()` tell when a pending event starts by its schedule
- `schedule.get_failed_conditions(id)` and `event:get_failed_conditions()` list the conditions that fail right now

### **V6**
- `:runtime_config()` keeps the event rules in memory only, the saved state gets the status, times, cycle progress, category and payload

### **V7**
- A cyclic `start_at` event finished early with `event:finish()` no longer starts the same occurrence again after the state is restored

### **V8**
- Weekdays are right in every year, not only in years that start on a Thursday: `weekly` cycles and `timestamp_to_date` gave the wrong weekday from 2027

</details>


## License

This project is licensed under the MIT License - see the LICENSE file for details.


## Issues and suggestions

If you have any issues, questions or suggestions please [create an issue](https://github.com/Insality/defold-schedule/issues).


## 👏 Contributors

<a href="https://github.com/Insality/defold-schedule/graphs/contributors">
  <img src="https://contributors-img.web.app/image?repo=insality/defold-schedule"/>
</a>


## ❤️ Support project ❤️

Your donation helps me stay engaged in creating valuable projects for **Defold**. If you appreciate what I'm doing, please consider supporting me!

[![Github-sponsors](https://img.shields.io/badge/sponsor-30363D?style=for-the-badge&logo=GitHub-Sponsors&logoColor=#EA4AAA)](https://github.com/sponsors/insality) [![Ko-Fi](https://img.shields.io/badge/Ko--fi-F16061?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/insality) [![BuyMeACoffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ffdd00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://www.buymeacoffee.com/insality)
