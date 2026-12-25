return function()
	local function deep_copy_state(state)
		local serialized = sys.serialize(state)
		return sys.deserialize(serialized)
	end

	local CONFIG_FIELDS = { "after", "after_options", "start_at", "end_at", "duration", "exceed_end_time", "infinity", "cycle", "conditions", "abort_on_fail", "catch_up", "min_time", "priority" }
	local STATE_FIELDS = { "status", "start_time", "end_time", "cycle_count", "next_cycle_time" }

	describe("Schedule Runtime Config", function()
		local schedule ---@type schedule
		local schedule_time
		local time = 0
		local is_open = true

		before(function()
			schedule = require("schedule.schedule")
			schedule_time = require("schedule.internal.schedule_time")

			schedule.reset_state()
			schedule_time.set_time_function(function() return time end)
			time = 0
			is_open = true
			schedule.register_condition("is_open", function()
				return is_open
			end)
		end)


		local function declare_offer(event_id, is_runtime_config)
			local builder = schedule.event(event_id)
				:category("liveops")
				:payload({ version = 1 })
				:start_at(100)
				:duration(50)
				:min_time(10)
				:priority(20)
				:cycle("every", { seconds = 200, skip_missed = true })
				:condition("is_open", {})
			if is_runtime_config then
				builder:runtime_config()
			end
			return builder:save()
		end


		local function assert_same_state(event_id_a, event_id_b)
			local state_a = schedule.get_event_state(event_id_a)
			local state_b = schedule.get_event_state(event_id_b)
			for _, field in ipairs(STATE_FIELDS) do
				assert(state_a[field] == state_b[field], "Field " .. field .. " differs at time " .. time .. ": "
					.. tostring(state_a[field]) .. " ~= " .. tostring(state_b[field]))
			end
		end


		local function run_until(end_time)
			while time < end_time do
				time = time + 25
				is_open = (time < 300 or time > 500)
				schedule.update()
				assert_same_state("offer_saved", "offer_runtime")
			end
		end


		it("Should keep the rules out of the saved state", function()
			declare_offer("offer", true)

			local saved_event = deep_copy_state(schedule.get_state()).events.offer
			for _, field in ipairs(CONFIG_FIELDS) do
				assert(saved_event[field] == nil, "Saved state should not have " .. field)
			end
			assert(saved_event.category == "liveops", "Saved state should keep the category")
			assert(saved_event.payload.version == 1, "Saved state should keep the payload")
			local saved_json = json.encode(schedule.get_state())
			assert(not string.find(saved_json, "\"cycle\"", 1, true), "JSON should not have the cycle")
			assert(not string.find(saved_json, "\"conditions\"", 1, true), "JSON should not have the conditions")
			assert(not string.find(saved_json, "\"start_at\"", 1, true), "JSON should not have the start_at")

			local event_state = schedule.get_event_state("offer")
			assert(event_state.duration == 50, "Rules should be readable from the event state")
			assert(event_state.cycle.seconds == 200, "Cycle should be readable from the event state")
		end)


		it("Should run the same as an event with the saved config", function()
			declare_offer("offer_saved", false)
			declare_offer("offer_runtime", true)

			run_until(1500)
			assert(schedule.get_event_state("offer_runtime").cycle_count > 0, "Cycles should run")
		end)


		it("Should keep the progress after a load and a new declaration", function()
			declare_offer("offer_saved", false)
			declare_offer("offer_runtime", true)
			run_until(425)

			local saved_state = deep_copy_state(schedule.get_state())
			schedule.reset_state()
			schedule.set_state(saved_state)
			declare_offer("offer_saved", false)
			declare_offer("offer_runtime", true)
			assert_same_state("offer_saved", "offer_runtime")
			assert(schedule.get_event_state("offer_runtime").cycle.seconds == 200, "Rules should come from the new declaration")

			run_until(1500)
		end)


		it("Should drop the rules of an old save on a new declaration", function()
			is_open = false
			declare_offer("offer", false)

			local saved_state = deep_copy_state(schedule.get_state())
			schedule.reset_state()
			schedule.set_state(saved_state)
			assert(rawget(schedule.get_event_state("offer"), "conditions"), "Old save should have the rules in its state")

			schedule.event("offer")
				:category("liveops")
				:start_at(100)
				:duration(50)
				:runtime_config()
				:save()

			local event_state = schedule.get_event_state("offer")
			for _, field in ipairs(CONFIG_FIELDS) do
				assert(rawget(event_state, field) == nil, "State should not have " .. field)
			end
			assert(event_state.conditions == nil, "Old conditions should not be merged")
			assert(event_state.cycle == nil, "Old cycle should not be merged")

			time = 100
			schedule.update()
			assert(schedule.get("offer"):get_status() == "active", "Event should start without the old conditions")
		end)


		it("Should finish a running event by its saved end time before the declaration", function()
			schedule.event("timer")
				:category("cooldown")
				:duration(3600)
				:runtime_config()
				:save()
			schedule.update()
			assert(schedule.get("timer"):get_status() == "active", "Timer should be active")

			local saved_state = deep_copy_state(schedule.get_state())
			schedule.reset_state()
			schedule.set_state(saved_state)

			time = 1800
			schedule.update()
			assert(schedule.get("timer"):get_status() == "active", "Timer should still be active")
			assert(schedule.get("timer"):get_time_left() == 1800, "Time left should come from the saved end time")

			time = 3600
			schedule.update()
			assert(schedule.get("timer"):get_status() == "completed", "Timer should complete by its saved end time")
		end)


		it("Should keep the saved times for a declaration without runtime_config", function()
			declare_offer("offer", true)
			time = 100
			schedule.update()
			assert(schedule.get("offer"):get_status() == "active", "Offer should be active")

			local saved_state = deep_copy_state(schedule.get_state())
			schedule.reset_state()
			schedule.set_state(saved_state)
			declare_offer("offer", false)

			local event_state = schedule.get_event_state("offer")
			assert(event_state.start_time == 100, "Start time should be kept")
			assert(event_state.end_time == 150, "End time should be kept")
			assert(rawget(event_state, "cycle"), "Rules should come from the declaration")

			time = 150
			schedule.update()
			assert(schedule.get("offer"):get_status() ~= "active", "Offer should end by its saved end time")
		end)
	end)
end
