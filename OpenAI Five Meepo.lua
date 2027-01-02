local script = {}

--[[
     ~ qLocalization
     ~ automatic localization wrapper for Lua menu interfaces

     ~ author: qfun (qfun_g9s)
]]

local qLocalization = (function()
	local lib = {}

	local a = function(...)
		return ...
	end

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers
	do
		helpers = {
			resolve = a(function(root, path)
				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return
					end

					root = root[key]
				end

				return root
			end),

			is_object = a(function(value)
				return type(value) == "table" or type(value) == "userdata"
			end),

			has_method = a(function(object, name)
				return helpers.is_object(object) and type(object[name]) == "function"
			end),

			is_menu_object = a(function(value)
				return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
			end),

			is_list = a(function(value)
				if type(value) ~= "table" or #value == 0 then
					return false
				end

				for i = 1, #value do
					if type(value[i]) ~= "string" then
						return false
					end
				end

				return true
			end),

			is_indexed_list = a(function(object)
				return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
			end),
		}
	end

	function lib.new(translations)
		local languages = {}

		for i, name in ipairs(state.lang and state.lang:List() or {}) do
			local code = name:match("%a+")

			if code and translations[code] then
				languages[i - 1] = code
			end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
			cache = {},
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

					return localization.languages[language_index] or "en"
				end),

				localize = a(function(path, language_index)
					if type(path) ~= "string" then
						return path
					end

					local language = methods.get_language(language_index)
					local lang_cache = localization.cache[language]
					if lang_cache == nil then
						lang_cache = {}
						localization.cache[language] = lang_cache
					end
					local cached = lang_cache[path]
					if cached ~= nil then
						return cached
					end

					local resolved = helpers.resolve(localization.translations[language], path)
						or helpers.resolve(localization.translations.en, path)
						or path
					lang_cache[path] = resolved
					return resolved
				end),

				has = a(function(path)
					if type(path) ~= "string" then
						return false
					end

					return helpers.resolve(localization.translations.en, path) ~= nil
						or helpers.resolve(localization.translations[methods.get_language()], path) ~= nil
				end),

				localize_items = a(function(items, language_index)
					local result, localized = {}, false

					for i = 1, #items do
						local value = items[i]

						if methods.has(value) then
							result[i] = methods.localize(value, language_index)
							localized = true
						else
							result[i] = value
						end
					end

					return result, localized
				end),

				apply = a(function(object, kind, path, language_index)
					if kind == "label" then
						object:ForceLocalization(methods.localize(path, language_index))
					elseif kind == "tooltip" then
						object:ToolTip(methods.localize(path, language_index))
					elseif kind == "items" then
						local value = object:Get()

						object:Update((methods.localize_items(path, language_index)))
						object:Set(value)
					end
				end),

				track = a(function(object, kind, path, apply_now)
					local record = localization.objects[object]

					if record == nil then
						record = {}
						localization.objects[object] = record
					end

					record[kind] = path

					if apply_now then
						methods.apply(object, kind, path)
					end
				end),

				register = a(function(object, path)
					if not methods.has(path) or not helpers.has_method(object, "ForceLocalization") then
						return
					end

					methods.track(object, "label", path, true)
				end),

				update = a(function(language_index)
					for object, record in pairs(localization.objects) do
						for kind, path in pairs(record) do
							methods.apply(object, kind, path, language_index)
						end
					end
				end),

				wrap = a(function(target, bind_self)
					if not helpers.is_object(target) then
						return target
					end

					local proxy

					proxy = setmetatable({}, {
						__index = function(_, key)
							local member = target[key]

							if type(member) ~= "function" then
								return member
							end

							return function(...)
								local args = table.pack(...)

								if bind_self and args[1] == proxy then
									table.remove(args, 1)
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths

								if setters[key] then
									if methods.has(args[1]) then
										methods.track(target, setters[key], args[1], false)

										args[1] = methods.localize(args[1])
									end
								else
									local name_index = bind_self and 1 or args.n

									if methods.has(args[name_index]) then
										name_path = args[name_index]
									end

									local items_index

									if key == "Combo" then
										items_index = 2
									elseif key == "Update" and helpers.is_indexed_list(target) then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = args[items_index]
											args[items_index] = items
										end
									end
								end

								local results

								if bind_self then
									results = table.pack(member(target, table.unpack(args, 1, args.n)))
								else
									results = table.pack(member(table.unpack(args, 1, args.n)))
								end

								for i = 1, results.n do
									local result = results[i]

									if helpers.is_menu_object(result) then
										if name_path then
											methods.register(result, name_path)
										end

										if item_paths then
											methods.track(result, "items", item_paths, false)
											item_paths = nil
										end

										results[i] = methods.wrap(result, true)
									end
								end

								if item_paths then
									methods.track(target, "items", item_paths, false)
								end

								return table.unpack(results, 1, results.n)
							end
						end,

						__newindex = function(_, key, value)
							target[key] = value
						end,
					})

					return proxy
				end),
			}
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,

			Get = methods.localize,
			Localize = methods.localize,

			Update = methods.update,
			Register = methods.register,

			Wrap = methods.wrap,

			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()

			for methods in pairs(state.instances) do
				methods.update(language_index)
			end
		end, true)
	else
		Log.Write("[qLocalization] Language widget not found, using English fallback")
	end

	return lib
end)()

local localization = qLocalization.new({
    en = {
        mc_g_main = "OpenAI Five Meepo",
        mc_g_update = "Auto Update",
        mc_upd_mode = "Mode",
        mc_upd_mode_tip = "Ask shows an update card. Auto installs updates and reloads scripts only in the main menu. Off checks only when requested.",
        mc_upd_m_ask = "Ask",
        mc_upd_m_auto = "Auto",
        mc_upd_m_off = "Off",
        mc_upd_status_lbl = "v1.0.1",
        mc_upd_st_idle = "%s (latest)",
        mc_upd_st_checking = "%s (checking...)",
        mc_upd_st_downloading = "Downloading %s...",
        mc_upd_st_avail = "Available: %s",
        mc_upd_st_ready = "Installed %s (reload)",
        mc_upd_st_err = "%s (no response)",
        mc_upd_st_nowrite = "%s (write error)",
        mc_upd_st_off = "%s (auto off)",
        mc_upd_check = "Check / Update",
        mc_upd_check_tip = "Check GitHub now and open the update card if a newer version is available.",
        mc_upd_changelog = "What's New",
        mc_upd_changelog_tip = "Show the changes for the current or available version.",
        mc_upd_reload = "Reload Scripts",
        mc_upd_reload_tip = "Apply an installed update. Reload is deferred until the main menu.",
        mc_upd_title = "OpenAI Five Meepo",
        mc_upd_card_avail = "Update available",
        mc_upd_card_done = "Updated",
        mc_upd_card_cur = "What's new",
        mc_upd_card_downloading = "Downloading update...",
        mc_upd_card_ready = "Update installed. Reload Umbrella scripts to apply.",
        mc_upd_card_fallback = "Stability fixes and improvements.",
        mc_upd_btn_update = "Update",
        mc_upd_btn_later = "Later",
        mc_upd_btn_skip = "Skip",
        mc_upd_btn_reload = "Reload now",
        mc_upd_btn_ok = "Got it",
        mc_upd_toast_ready = "[OpenAI Five Meepo] Updated to %s! Reloading...",
        mc_upd_toast_ready_manual = "[OpenAI Five Meepo] Updated to %s! Reload when back in the main menu.",
        mc_upd_toast_avail = "[OpenAI Five Meepo] New version %s is available",
        mc_upd_toast_latest = "[OpenAI Five Meepo] Already on the latest version (%s)",
        mc_g_items = "Item Settings",
        mc_g_utils = "Utilities",
        mc_g_keys = "Hotkeys",
        mc_g_dodge = "Dodge",
        mc_g_hud = "HUD",
        mc_stack_at = "#%d pull :%s",
        mc_stack_pulling = "#%d pulling",
        mc_stack_ok = "Stack confirmed",
        mc_camp_gpm = "#%d ≈ %d gold/min",
        mc_camp_total = "Total for visible creeps",
        mc_camp_bounties = "Gold per creep",
        mc_camp_no_creeps = "No visible creeps",
        mc_camp_fog = "Camp in fog of war",
        mc_reason_blink_cd = "Blink on cooldown",
        mc_reason_blink_missed = "Blink did not move Meepo",
        mc_reason_blink_range = "Target outside Blink range",
        mc_reason_blink_target = "Blink target lost",
        mc_reason_blink_crowd = "Too many enemies near target (%d)",
        mc_reason_poof_alt = "Poof alt-cast is on",
        mc_reason_poof_mana = "Poof needs %d more mana",
        mc_reason_poof_root = "Root blocks Poof",
        mc_reason_poof_silence = "Silence blocks Poof",
        mc_reason_poof_control = "Hard control blocks escape Poof",
        mc_reason_poof_duel = "Duel blocks escape Poof",
        mc_reason_fling = "No safe Fling landing",
        mc_capture = "Recording HUD",
        mc_capture_tip = "Shows every Meepo's Earthbind, Poof and recent combat decisions in one panel.",
        mc_capture_net = "Earthbind",
        mc_capture_ready = "Ready",
        mc_capture_cast = "Casting",
        mc_capture_cd = "CD %.1fs",
        mc_capture_stun = "Disabled",
        mc_capture_silence = "Silenced",
        mc_capture_root = "Rooted",
        mc_capture_mp = "No mana",
        mc_capture_anchor = "Fountain anchor",
        mc_capture_anchor_swap = "Poof from fountain",
        mc_capture_healing = "Recovering",
        mc_capture_hold_combo = "Waiting for combo key release",
        mc_capture_unsafe_poof = "Poof unsafe during incoming damage or disable",
        mc_capture_reserve_poof = "Poof reserved for fountain",
        mc_capture_escape = "Escape Poof ordered",
        mc_capture_dps = "Attacks deal more damage",
        mc_capture_poof_range = "Outside Poof radius",
        mc_capture_net_range = "Earthbind out of range",
        mc_capture_net_chain = "Waiting to chain Earthbind",
        mc_capture_net_flight = "Earthbind in flight",
        mc_capture_net_unavailable = "No free Earthbind caster",
        mc_capture_target_immune = "Target immune",
        mc_capture_no_target = "No combo target",
        mc_capture_net_next = "Reserved for next Earthbind",
        mc_capture_ethereal = "Ethereal Blade",
        mc_capture_bkb = "BKB order",
        mc_capture_dodge = "Dodge: %s",
        mc_dodge_walk = "Walk",
        mc_dodge_blink = "Blink",
        mc_dodge_force = "Force Staff",
        mc_dodge_dispel = "Disperser",
        mc_dodge_dig = "Dig",
        mc_dodge_bkb = "BKB",
        mc_capture_laguna = "Laguna Blade hit: %d",
        mc_capture_laguna_ether = "Laguna Blade in Ethereal: %d",
        mc_capture_laguna_risk = "Ethereal skipped: Laguna Blade threat",
        mc_capture_laguna_ally_ether = "Laguna in allied Ethereal: %d",
        mc_capture_laguna_enemy_ether = "Laguna in enemy Ethereal: %d",
        mc_capture_anchor_unavailable = "Anchor unavailable for Poof",
        mc_capture_carried = "Carried",
        mc_capture_out_of_game = "Out of game",
        mc_alt_hint = "Turn off Poof alt-cast to use individual Meepo orders.",
        mc_g_combo = "Combo",
        mc_g_save = "Auto Save",
        mc_manual_seconds = "Manual control duration",
        mc_manual_tip = "Pauses farming and automatic nets for the selected duration. Dodging pauses for 0.35 s after each order unless the threat is critical.",
        mc_net_stats = "Earthbind statistics",
        mc_net_stats_tip = "Confirmed hits / automatic orders against a specific target, by Meepo. Cursor casts are excluded.",
        mc_net_summary = "Nets",
        mc_anchor_home = "Anchor at fountain",
        mc_anchor_return = "Anchor returning",
        mc_anchor_wait = "Waiting for anchor",
        mc_farm_avoid = "Avoid attack areas (s)",
        mc_farm_avoid_tip = "Avoid farm targets and routes within 1100 units of a recent ambush. Set to 0 to disable.",
        mc_farm_rescue = "Emergency saves on auto farm",
        mc_farm_rescue_tip = "Only protects clones working on farm orders. Manual orders and combo cancel it. Uses enabled Poof, Dig and TP.",
        mc_farm_protected = "Farm guard",
        mc_farm_travel = "Poof for farm travel",
        mc_farm_travel_tip = "Allows travel between camps and return from the fountain. Does not affect combat or saves.",
        mc_g_farm = "Auto Farm",

        mc_enable = "Enable",
        mc_enable_tip = "Master switch for OpenAI Five.",
        mc_dota_meepo = "Dota settings for Meepo",
        mc_dota_meepo_tip = "Enables quick cast and cast on key down. Sets hero auto-attack to Standard and summoned auto-attack to 0.\nEnables selection groups and disables auto-selection of summons. Turn off to restore saved settings.",

        mc_poof_gather = "Poof to selected",
        mc_poof_gather_tip = "Other Meepos Poof to your selected (or main) Meepo.",
        mc_poof_self = "Poof on self",
        mc_poof_self_tip = "Each Meepo casts Poof in place.",
        mc_poof_cursor = "Poof to cursor",
        mc_poof_cursor_tip = "Poofs all ready Meepos to the Meepo closest to cursor and selects them.",
        mc_net_cursor = "Earthbind to cursor",
        mc_net_cursor_tip = "Throws Earthbind from the nearest ready Meepo toward the cursor.",
        mc_net_spread = "Earthbind spread",
        mc_net_spread_tip = "Throws Earthbind in 8 directions around the cursor.\nUseful against invisible heroes.",

        mc_combo_key = "Combo key",
        mc_combo_key_tip = "Hold to lock the enemy hero under the cursor. Manual orders briefly pause combo for that Meepo.",
        mc_combo_spells = "Spells",
        mc_items_use = "Combo items",
        mc_cast_guard = "Cancel wasted casts",
        mc_cast_guard_tip = "Stops Poof, Earthbind or an item if the target dies,\nblinks away, or turns on BKB, Lotus, Counterspell or Linken.",
        mc_cast_guard_gear = "Cast cancel",
        mc_cast_guard_manual = "Also cancel manual casts",
        mc_cast_guard_manual_tip = "Also stops your own targeted casts during the windup.",
        mc_preblink = "Poof before Blink",
        mc_synergy = "Umbrella orders",
        mc_cb_sync = "Creep block with clones",
        mc_cb_tip = "Hold the Creep Blocker key to steer selected clones with the cursor. They brake briefly in front of allied creeps.",
        mc_order_trace = "Order log",
        mc_order_trace_tip = "Records the last 64 orders for your Meepos.\nOrder changes appear in the console. Full history via qMCP: get_meepo_order_trace.",
        mc_rescue_trace = "Rescue diagnostics",
        mc_rescue_trace_tip = "Writes fountain rotation, dodge decisions and Dig casts to debug.log.\nOn death, also writes recent orders, control and HP changes.",
        mc_synergy_tip = "Yields to external orders and Humanizer per Meepo.\nManual orders retain their usual priority.",
        mc_preblink_tip = "Casts Poof on the Meepo about to Blink.\nIf Blink is disabled by damage, pending Poofs stop.",
        mc_net_tp = "Net on teleport",
        mc_net_tp_tip = "Throws Earthbind at a visible enemy hero channeling teleport.",
        mc_net_channel = "Net channeling spells",
        mc_net_channel_tip = "Throws Earthbind at a visible enemy who is channeling.",
        mc_anti_init = "Anti-initiation",
        mc_anti_init_tip = "Throws Earthbind at an enemy who blinks onto Meepos\nor charges in as Spirit Breaker.",
        mc_hit_run = "Hit and run",
        mc_hit_run_tip = "After an attack, steps the Meepo back before the next hit.",
        mc_fog_time = "Keep combo in fog",
        mc_fog_time_tip = "How long to keep chasing and netting the last known point.",
        mc_safe_combo = "Smart combo",
        mc_safe_combo_tip = "Checks landing zones and incoming control. Keeps one clone back for a net or an escape when possible, and prioritizes heroes over illusions.",
        mc_safe_chase = "Limit pursuit",
        mc_safe_chase_tip = "Stops automatic pursuit into enemy tower or fountain range. Manual orders remain available.",
        mc_combo_bkb = "BKB in combo",
        mc_combo_bkb_tip = "Uses BKB in combo when enough enemies are nearby or HP is low.",
        mc_combo_bkb_enemies = "BKB min enemies",
        mc_combo_bkb_hp = "BKB below HP",
        mc_linkens = "Break Linken's",
        mc_linkens_tip = "Drag to set the order used to break Linken's Sphere.",
        mc_target_ring = "Target ring",
        mc_target_ring_tip = "Draws a ring and a line to the combo target.",
        mc_hide_menu = "Hide HUD with menu",
        mc_hide_menu_tip = "Hides OpenAI Five panels while the Umbrella menu is open.",
        mc_hud_ctrl = "Drag HUD with Ctrl",
        mc_hud_ctrl_tip = "Hold Ctrl to click or drag the HUD.",
        mc_combo_mana_warn = "Warn on low Poof mana",
        mc_combo_mana_warn_tip = "Warns before and during combo when clones lack mana to Poof.",
        mc_mana_no_combo = "No Poof mana on clones (%d/%d)",
        mc_mana_low_combo = "Low Poof mana: %d/%d clones",
        mc_mana_tag_no = "No Poof mana %d/%d",
        mc_mana_tag_low = "Poof mana %d/%d",
        mc_combo_opts = "Combo options",
        mc_combo_opts_gear = "Combo options",
        mc_combo_who = "Who fights",
        mc_who_all = "All Meepos",
        mc_who_sel = "Selected Meepos",
        mc_who_nearby = "All nearby",
        mc_combo_bm = "Injured avoid Blade Mail",
        mc_combo_bm_tip = "Low-HP Meepos stop hitting targets under Blade Mail and step back.",
        mc_combo_poof_dps = "Smart Poof DPS check",
        mc_combo_poof_dps_tip = "In melee range, only casts Poof if it out-damages attacks or closes distance.",
        mc_combo_fling = "Chain Fling Release",
        mc_combo_fling_tip = "Picks up a healthy Meepo for Fling.\nTimes the throw for the end of the previous slow.",
        mc_combo_main_join = "Main Poof to clones",
        mc_combo_main_join_tip = "Allow the main Meepo to Poof onto clones during combo.",
        mc_combo_bodyblock = "Bodyblock with 1 Meepo",
        mc_combo_bodyblock_tip = "Sends one healthy free clone ahead of a running target to bodyblock while the rest attack.",
        mc_preblink_max = "Max enemies for Blink",
        mc_preblink_max_tip = "Limits enemies near the target for Blink.\n5 disables the limit.",
        mc_combo_fov = "Radius from cursor",
        mc_combo_fov_tip = "Maximum distance from the cursor\nto a target in pixels.",

        mc_save_dig = "Auto Dig",
        mc_save_dig_gear = "Dig settings",
        mc_save_dig_hp = "Dig HP threshold",
        mc_save_shard = "Auto Shard",
        mc_save_shard_tip = "Picks up a wounded or disabled Meepo.\nEnable Fling in Save tools to throw to safety.",
        mc_save_shard_gear = "Shard settings",
        mc_save_shard_hp = "Shard HP threshold",
        mc_save_poof = "Save Poof",
        mc_save_one = "One save per tick",
        mc_save_one_tip = "Processes only the most urgent Meepo per update tick.",
        mc_save_poof_tip = "Poofs to a safe ally or fountain anchor.\nStarts earlier if the Meepo is rapidly losing health.",
        mc_save_poof_gear = "Poof and TP settings",
        mc_save_poof_hp = "Poof and TP HP threshold",
        mc_save_who = "Who can Poof to safety",
        mc_save_who_all = "All Meepos",
        mc_save_who_clones = "Clones only",
        mc_save_who_main = "Main only",
        mc_save_tp = "Save TP",
        mc_save_tp_tip = "TPs to base when no enemies are within 700 range.\nSet the HP threshold in Save Poof settings.",
        mc_save_bkb = "Auto BKB",
        mc_save_bkb_tip = "Uses BKB against detected enemy casts and incoming stuns.\nCan also dispel silence or root on a wounded Meepo in combat.",
        mc_anchor = "Fountain anchor",
        mc_anchor_tip = "Keeps a clone at the fountain for Save Poof.\nDuring fights, rotates injured or low-mana clones through the fountain.",
        mc_save_tools = "Save tools",
        mc_save_tools_tip = "Disperser, Ethereal Blade, Hurricane Pike,\nEarthbind and Fling.",
        mc_save_dodge = "Spread from AoE",
        mc_save_dodge_tip = "Moves nearby Meepos away from an affected ally,\nincluding selected clones. Reacts to Cursed Crown,\nWinter's Curse, Chain Frost, Noxious Plague,\nBlack Hole, Soulbind, X Marks and Sticky Bomb.",
        mc_dodger = "Dodge spells",
        mc_dx_neutral = "Neutral control and Roshan",
        mc_dx_neutral_tip = "Umbrella handles War Stomp, Ensnare, Hurl Boulder and Roshan Slam. OpenAI Five handles Blink and Dig. Neutral dodges in OpenAI Five use movement only.",
        mc_dx_share = "Coordinate with Umbrella",
        mc_dx_share_tip = "Reserves Dig and enabled Meepo dodge rules for OpenAI Five. Previous settings return on exit.",
        mc_dodger_tip = "Walks out of danger. Defensive Blink and Dig follow their individual settings.",
        mc_dx_options = "Match report",
        mc_dx = "Dodge 2.0 | Diagnostics",
        mc_dx_tip = "Stores 64 events per match. Orders and exits are not confirmed dodges.\nDamage events depend on client callbacks.",
        mc_dx_panel = "Show recent decisions",
        mc_dx_zones = "Danger outlines and timing",
        mc_dx_rules = "Spells to dodge",
        mc_dx_tip_rules = "Affects Dodge only. Other rescue tools remain independent.",
        mc_dx_main = "Main Meepo reserve",
        mc_dx_clones = "Clone reserve",
        mc_dx_tip_time = "Additional reaction margin in milliseconds. Larger values leave less time for walking.",
        mc_dx_dump = "Write report to debug.log",
        mc_dx_clear = "Clear match statistics",
        mc_dx_title = "Orders %d   Exits %d   Damage events %s",
        mc_dx_empty = "No events yet",
        mc_dx_unknown = "Unknown source",
        mc_dx_hit = "Damage",
        mc_dx_dead = "Death",
        mc_dx_exit = "Left zone",
        mc_dx_stuck = "Move stalled",
        mc_dx_confirm = "Blink confirmed",
        mc_dx_miss = "Blink unconfirmed",
        mc_dx_walk = "Walk",
        mc_dx_busy = "Busy",
        mc_dx_control = "Controlled or carried",
        mc_dx_late = "Too late",
        mc_dx_warn = "Warning",
        mc_dx_hold = "Low risk",
        mc_dx_cancel = "Stop Poof",
        mc_dx_wait = "Waiting",
        mc_dx_block = "No safe action",
        mc_dx_root = "Rooted",
        mc_dx_far = "Exit too far",
        mc_dx_pos = "No safe point",
        mc_dx_cosmic = "Cosmic target",
        mc_dx_dispel = "Dispel",
        mc_dodger_options = "Dodge tools",
        mc_dodger_blink = "Defensive Blink",
        mc_dodger_blink_tip = "Blinks to a safe spot when Meepo cannot walk out of a dangerous cast in time.",

        mc_farm_enable = "Auto Farm",
        mc_farm_enable_tip = "Farms safe neutral camps automatically when not in combo.",
        mc_control_tag = "Disable ~%.1f s",
        mc_wg = "Windguild",
        mc_wg_tip = "Optional client libraries for dodging, rescue and farming. Uses the public API when unavailable.",
        mc_wg_opts = "Windguild settings",
        mc_wg_prediction = "Lethal damage forecast",
        mc_wg_prediction_tip = "Two consistent lethal forecasts can block a Poof that would finish too late. Early Dig has its own switch.",
        mc_wg_dig = "Allow early Dig",
        mc_wg_dig_tip = "Requires two consistent forecasts. Recent damage can extend the warning window from 0.55 to 0.75 s.",
        mc_wg_report = "Check methods and write report",
        mc_wg_summary = "Windguild · found %d/%d · used %d · errors %d · debug.log",
        mc_wg_lethal = "Lethal risk",
        mc_wg_clock = "Risk %.1f s",
        mc_smart = "Smart save",
        mc_smart_tip = "Estimates incoming spell and attack damage for each Meepo.\nChecks Poof destinations and time for Dig.",
        mc_smart_opts = "Rescue forecast",
        mc_horizon = "Forecast window",
        mc_incoming = "Show predicted damage",
        mc_forecast = "Expected damage",
        mc_smart_order = "Rescue order",
        mc_smart_farm = "Smart farming 2.0",
        mc_sf_tip = "Ranks camps and waves by risk, gold and XP. Weights change at 15:00. If both are zero, only gold counts. GPM stays gold-only.",
        mc_farm_gold_early = "Gold before 15 min",
        mc_farm_xp_early = "XP before 15 min",
        mc_farm_gold_late = "Gold from 15 min",
        mc_farm_xp_late = "XP from 15 min",
        mc_risk_weight = "Risk penalty",
        mc_risk_map = "Show risk on camp markers",
        mc_risk_hint = "Red means unsafe. Orange means enemies were seen nearby. Numbers show a relative risk score from 0 to 100.",
        mc_farm_est = "Show estimated GPM above Meepos",
        mc_farm_camp_gold = "Camp ~%dg",
        mc_farm_wave_gold = "Wave ~%dg",
        mc_farm_heal = "Returning to heal",
        mc_farm_flee = "Retreating",
        mc_farm_wait = "Waiting for safe route",
        mc_sf_hp = "Retreat below HP",
        mc_dmg_tag = "~%d damage · %.1f s",
        mc_farm_gear = "Farm settings",
        mc_farm_key = "Auto Farm hotkey",
        mc_farm_key_tip = "Toggles Auto Farm on or off.",
        mc_farm_waves = "Farm safe lane waves",
        mc_farm_waves_tip = "Also clears enemy lane waves pushing near allied towers when safe.",
        mc_farm_wave_hp = "Prefer waves below HP",
        mc_farm_wave_hp_tip = "Prefer lane waves over distant camps when HP is below this value.",
        mc_farm_who = "Who farms",
        mc_farm_clones = "Clones only",
        mc_farm_unsel = "Unselected Meepos",
        mc_farm_all = "All Meepos",
        mc_farm_poof = "Poof to damage creeps",
        mc_farm_guard = "Keep one escape Poof",
        mc_farm_guard_tip = "Keeps mana for Poof and stops spending it on farm when enemies approach or disappear nearby.",
        mc_farm_low_mp = "Low mana",
        mc_farm_gank = "Retreat when enemies disappear",
        mc_farm_gank_tip = "Count enemies missing for 0.4s near each Meepo or farm target. A returning enemy must stay visible for 2s. Each alert lasts up to 10s.",
        mc_farm_gank_count = "Missing outside mid",
        mc_farm_gank_mid = "Missing in mid",
        mc_farm_gank_mid_tip = "Mid is estimated from the central diagonal of the map.",
        mc_farm_gank_radius = "Nearby enemy radius",
        mc_farm_gank_window = "Disappearance window (s)",
        mc_farm_mana = "Poof mana reserve",
        mc_farm_mana_tip = "Minimum mana % kept after a farm Poof.",
        mc_farm_keep_poofs = "Keep combo Poofs",
        mc_farm_keep_poofs_tip = "Always leave enough mana for this many Poofs after farming.",
        mc_farm_poof_out = "Poof from fountain",
        mc_farm_poof_out_tip = "After healing at fountain, Poofs to a safe ally instead of walking across the map.",
        mc_farm_stack = "Auto-stack camps",
        mc_farm_stack_tip = "Times each pull using the spawn box, movement speeds and attack windup. Compares stacking with clearing or moving to another camp.",
        mc_farm_ancients = "Farm ancients",
        mc_farm_ancients_tip = "Allow clones to farm ancient neutral camps.",
        mc_farm_enemy_jg = "Farm enemy jungle",
        mc_farm_enemy_jg_tip = "Allow clones to farm camps on the enemy side of the map when safe.",
        mc_farm_runes = "Pick up runes",
        mc_farm_runes_tip = "Farming clones pick up safe nearby runes automatically.",
        mc_farm_markers = "Camp markers (click toggle)",
        mc_farm_markers_tip = "Shows assigned Meepos and the gold bounty range for visible camp creeps. Hold Alt and hover over the marker for gold per creep. Click to toggle the camp.",

        mc_pick_low = "Lowest HP",
        mc_pick_low_tip = "Selects the available Meepo with the lowest HP %.\nDoes not issue a move or cast.",
        mc_gather_weak = "Poof to weakest",
        mc_gather_weak_tip = "All free Meepos Poof to the clone with the lowest HP percent.",
        mc_gather_anchor = "Poof to anchor",
        mc_gather_anchor_tip = "All free Meepos Poof to the fountain anchor.",
        mc_cancel_poofs = "Cancel Poofs",
        mc_cancel_poofs_tip = "Issues STOP to all Meepos currently casting Poof.",
        mc_select_free = "Select free",
        mc_select_free_tip = "Selects all Meepos that are not casting, saving or anchoring.",
        mc_all_home = "All to fountain",
        mc_all_home_tip = "All free Meepos Poof to the anchor or TP home.",
        mc_bind_low = "OpenAI Five: Select lowest HP",
        mc_hud_alt = "Require Alt for clicks",
        mc_hud_alt_tip = "Hold Alt to click or drag the HUD.\nCamp markers also require Alt.",
        mc_hud_tips = "Show HUD hints",
        mc_hud_tips_tip = "Hover a row for exact HP, mana and current action.",
        mc_farm_restore = "Enable all camps",
        mc_farm_restore_tip = "Clears manual camp exclusions for this match.",
        mc_seconds = "%d s",
        mc_hud_enable = "Meepo HUD",
        mc_hud_enable_tip = "Shows health, mana and cooldowns\nfor Meepo and his clones.",
        mc_hud_gear = "HUD appearance",
        mc_pro_layout = "Tactical HUD",
        mc_pro_drag = "Drag the header to move the panel",
        mc_pro_weak = "Select the available Meepo with the lowest HP percentage",
        mc_pro_focus = "Low HP",
        mc_pro_reset = "Reset tactical panel position",
        mc_pro_x = "Tactical X (0 = auto)",
        mc_pro_y = "Tactical Y (0 = auto)",
        mc_pro_labels = "Keep overhead indicators",
        mc_pro_labels_tip = "Also show farm and threat text above Meepos. Other overhead settings are unchanged.",
        mc_pro_idle = "Ready",
        mc_pro_manual = "Manual",
        mc_pro_external = "External",
        mc_pro_attack = "Attack",
        mc_pro_move = "Moving",
        mc_pro_combo = "Combo",
        mc_pro_anchor = "Anchor",
        mc_field_cover = "Rear anchor",
        mc_pro_dodge = "Dodge",
        mc_pro_save = "Rescue",
        mc_pro_farm = "Camp",
        mc_pro_wave = "Lane",
        mc_pro_pull = "Stack",
        mc_pro_regen = "Healing",
        mc_pro_back = "Retreat",
        mc_pro_wait = "Waiting",
        mc_pro_cc = "Disabled",
        mc_spawn_guard = "Spawn protection",
        mc_blocking = "Block",
        mc_guide = "Cursor",
        mc_pro_dead = "Respawn in %d s",
        mc_pro_hit = "~%d dmg",
        mc_pro_cast = "Casting",
        mc_pro_control = "Disable",
        mc_pro_empty = "No target",
        mc_hud_layout = "Panel style",
        mc_hud_dock = "Align list with Dota portraits",
        mc_hud_dock_tip = "Shows HP, mana and cooldowns next to portraits.",
        mc_hud_layout_tip = "Choose Dota portraits, tactical HUD, columns, vertical list or compact list.",
        mc_hud_dota = "Dota portraits",
        mc_hud_cols = "Horizontal columns",
        mc_hud_rows = "Vertical list",
        mc_hud_compact = "Compact list",
        mc_hud_scale = "Panel scale",
        mc_hud_x = "Position X",
        mc_hud_y = "Position Y",
        mc_hud_head_nums = "Numbers above Meepos",
        mc_hud_head_nums_tip = "Shows compact clone numbers (1-5) next to each Meepo's health bar.",
        mc_hud_head_poof = "Poof bar above Meepos",
        mc_hud_head_poof_tip = "Shows a mini Poof cooldown bar under each Meepo's head number.",
        mc_perf_enable = "Measure script time",
        mc_perf_tip = "Average and peak HUD and update times.\nAlso works with the HUD hidden.",
        mc_perf_hud = "HUD",
        mc_perf_update = "Update",
        mc_perf_format = "%s  %.2f ms avg  %.2f ms peak",
        mc_perf_wait = "%s  collecting samples",
        mc_perf_hidden = "HUD  hidden",
        mc_perf_forecast = "Forecast",
        mc_perf_save = "Rescue",
        mc_perf_farm = "Farm",
        mc_perf_world = "World",
        mc_perf_dodger = "Dodge",
        mc_perf_detail = "%s  %.2f ms",
        mc_hint_damage = "Incoming damage ~%d, first hit in %.1f s",
        mc_hint_control = "Disable in %.1f s",
        mc_hint_target = "Target HP %.0f%%",
        mc_perf_unavailable = "Script timer unavailable",
        mc_perf_fallback = "Approximate timing (os.clock)",

        mc_hud_tip_all = "Select all available Meepos except the anchor",
        mc_hud_tip_farm_on = "Auto Farm: ON",
        mc_hud_tip_farm_off = "Auto Farm: OFF",
        mc_hud_tip_anchor_on = "Fountain anchor: ON",
        mc_hud_tip_anchor_off = "Fountain anchor: OFF",
        mc_hud_tip_layout = "Cycle HUD layouts",

        mc_bind_combo = "OpenAI Five: Combo",
        mc_bind_gather = "OpenAI Five: Poof to selected",
        mc_bind_self = "OpenAI Five: Poof on self",
        mc_bind_farm = "OpenAI Five: Auto Farm",
        mc_bind_poof_cur = "OpenAI Five: Poof all to cursor",
        mc_bind_net_cur = "OpenAI Five: Earthbind to cursor",
    },
    ru = {
        mc_g_main = "OpenAI Five Meepo",
        mc_g_update = "Автообновление",
        mc_upd_mode = "Режим",
        mc_upd_mode_tip = "Спрашивать показывает карточку обновления. Авто устанавливает обновление и перезагружает скрипты только в главном меню. Выкл проверяет только вручную.",
        mc_upd_m_ask = "Спрашивать",
        mc_upd_m_auto = "Авто",
        mc_upd_m_off = "Выкл",
        mc_upd_status_lbl = "v1.0.1",
        mc_upd_st_idle = "%s (последняя)",
        mc_upd_st_checking = "%s (проверка...)",
        mc_upd_st_downloading = "Скачиваем %s...",
        mc_upd_st_avail = "Доступно: %s",
        mc_upd_st_ready = "Установлено %s (перезагрузка)",
        mc_upd_st_err = "%s (нет ответа)",
        mc_upd_st_nowrite = "%s (ошибка записи)",
        mc_upd_st_off = "%s (авто выкл)",
        mc_upd_check = "Проверить / Обновить",
        mc_upd_check_tip = "Проверить GitHub и открыть карточку, если найдена новая версия.",
        mc_upd_changelog = "Что нового",
        mc_upd_changelog_tip = "Показать изменения текущей или доступной версии.",
        mc_upd_reload = "Перезагрузить скрипты",
        mc_upd_reload_tip = "Применить установленное обновление. Во время матча перезагрузка откладывается до главного меню.",
        mc_upd_title = "OpenAI Five Meepo",
        mc_upd_card_avail = "Доступно обновление",
        mc_upd_card_done = "Обновлено",
        mc_upd_card_cur = "Что нового",
        mc_upd_card_downloading = "Скачиваем обновление...",
        mc_upd_card_ready = "Обновление установлено. Перезагрузи скрипты Umbrella.",
        mc_upd_card_fallback = "Исправления стабильности и улучшения.",
        mc_upd_btn_update = "Обновить",
        mc_upd_btn_later = "Позже",
        mc_upd_btn_skip = "Пропустить",
        mc_upd_btn_reload = "Перезагрузить",
        mc_upd_btn_ok = "Понятно",
        mc_upd_toast_ready = "[OpenAI Five Meepo] Обновлено до %s! Перезагрузка...",
        mc_upd_toast_ready_manual = "[OpenAI Five Meepo] Обновлено до %s! Перезагрузи в главном меню.",
        mc_upd_toast_avail = "[OpenAI Five Meepo] Доступна новая версия %s",
        mc_upd_toast_latest = "[OpenAI Five Meepo] Уже установлена последняя версия (%s)",
        mc_g_items = "Настройки предметов",
        mc_g_utils = "Утилиты",
        mc_g_keys = "Клавиши",
        mc_g_dodge = "Уклонение",
        mc_g_hud = "Панель",
        mc_stack_at = "#%d отвод :%s",
        mc_stack_pulling = "#%d отводит",
        mc_stack_ok = "Стак подтверждён",
        mc_camp_gpm = "#%d ≈ %d зол./мин",
        mc_camp_total = "Итого за видимых крипов",
        mc_camp_bounties = "Золото за крипа",
        mc_camp_no_creeps = "Видимых крипов нет",
        mc_camp_fog = "Лагерь в тумане войны",
        mc_reason_blink_cd = "Blink на перезарядке",
        mc_reason_blink_missed = "Прыжок Blink не подтверждён",
        mc_reason_blink_range = "Цель вне дальности Blink",
        mc_reason_blink_target = "Цель Blink потеряна",
        mc_reason_blink_crowd = "Слишком много врагов у цели (%d)",
        mc_reason_poof_alt = "Включён Alt-Cast Poof",
        mc_reason_poof_mana = "Для Poof не хватает маны: %d",
        mc_reason_poof_root = "Рут блокирует Poof",
        mc_reason_poof_silence = "Сайленс блокирует Poof",
        mc_reason_poof_control = "Контроль блокирует сейв-Пуф",
        mc_reason_poof_duel = "Poof для отхода недоступен во время Duel",
        mc_reason_fling = "Нет точки для сейва Fling",
        mc_capture = "HUD для записи",
        mc_capture_tip = "Показывает сетку, Poof и последние решения комбо по каждому Мипо в одной панели.",
        mc_capture_net = "Сетка",
        mc_capture_ready = "Готово",
        mc_capture_cast = "Каст",
        mc_capture_cd = "КД %.1f с",
        mc_capture_stun = "Контроль",
        mc_capture_silence = "Сайленс",
        mc_capture_root = "Под рутом",
        mc_capture_mp = "Нет маны",
        mc_capture_anchor = "Якорь на фонтане",
        mc_capture_anchor_swap = "Poof с фонтана",
        mc_capture_healing = "Восстанавливается",
        mc_capture_hold_combo = "Ждёт отпускания комбо",
        mc_capture_unsafe_poof = "Опасный Poof под урон или контроль",
        mc_capture_reserve_poof = "Poof сохранён для фонтана",
        mc_capture_escape = "Приказ на сейв-Poof",
        mc_capture_dps = "Атаки выгоднее Poof",
        mc_capture_poof_range = "Цель вне радиуса Poof",
        mc_capture_net_range = "Цель вне дальности сетки",
        mc_capture_net_chain = "Ждём конца контроля для сетки",
        mc_capture_net_flight = "Сетка уже летит",
        mc_capture_net_unavailable = "Нет свободного Мипо с сеткой",
        mc_capture_target_immune = "Цель неуязвима для заклинания",
        mc_capture_no_target = "Нет цели для комбо",
        mc_capture_net_next = "Мипо оставлен для следующей сетки",
        mc_capture_ethereal = "Ethereal Blade",
        mc_capture_bkb = "Команда БКБ",
        mc_capture_dodge = "Уклонение: %s",
        mc_dodge_walk = "Отход",
        mc_dodge_blink = "Blink",
        mc_dodge_force = "Force Staff",
        mc_dodge_dispel = "Disperser",
        mc_dodge_dig = "Dig",
        mc_dodge_bkb = "БКБ",
        mc_capture_laguna = "Попадание Laguna Blade: %d",
        mc_capture_laguna_ether = "Laguna Blade в эфир: %d",
        mc_capture_laguna_risk = "Пропуск Ethereal: угроза Laguna Blade",
        mc_capture_laguna_ally_ether = "Laguna в союзный эфир: %d",
        mc_capture_laguna_enemy_ether = "Laguna во вражеский эфир: %d",
        mc_capture_anchor_unavailable = "Якорь недоступен для Poof",
        mc_capture_carried = "Подхвачен",
        mc_capture_out_of_game = "Вне игры",
        mc_alt_hint = "Для отдельных приказов Мипо отключи альтернативный каст Poof.",
        mc_g_combo = "Комбо",
        mc_g_save = "Спасение",
        mc_manual_seconds = "Ручное управление, сек.",
        mc_manual_tip = "Приостанавливает фарм и автоматические сетки на выбранное время. После каждого приказа уклонение приостанавливается на 0,35 с. При критической угрозе паузы нет.",
        mc_net_stats = "Статистика сеток",
        mc_net_stats_tip = "Подтверждённые попадания / автоматические приказы по конкретной цели для каждого Мипо. Броски по курсору не учитываются.",
        mc_net_summary = "Сетки",
        mc_anchor_home = "Якорь на фонтане",
        mc_anchor_return = "Якорь возвращается",
        mc_anchor_wait = "Ожидание якоря",
        mc_farm_avoid = "Обход мест нападений, сек.",
        mc_farm_avoid_tip = "Исключает цели и маршруты фарма в радиусе 1100 от места нападения. Ноль отключает обход.",
        mc_farm_rescue = "Аварийный сейв на автофарме",
        mc_farm_rescue_tip = "Работает только для клонов на автофарме. Ручной приказ и комбо отменяют защиту. Учитывает настройки Пуфа, Dig и ТП.",
        mc_farm_protected = "Защита фарма",
        mc_farm_travel = "Перемещения через Poof на фарме",
        mc_farm_travel_tip = "Разрешает перелёты между лагерями и возврат с фонтана. Не влияет на комбо и сейвы.",
        mc_g_farm = "Автофарм",

        mc_enable = "Включить",
        mc_enable_tip = "Главный переключатель OpenAI Five.",
        mc_dota_meepo = "Настройки Dota под Мипо",
        mc_dota_meepo_tip = "Включает быстрый каст и срабатывание при нажатии. Для автоатаки героя задаёт Standard, для призванных юнитов ставит 0.\nВключает группы выделения и отключает автовыделение призванных. Выключи для возврата прежних значений.",

        mc_poof_gather = "Пуф к цели",
        mc_poof_gather_tip = "Остальные Мипо пуфают к выбранному (или главному) Мипо.",
        mc_poof_self = "Пуф на месте",
        mc_poof_self_tip = "Каждый Мипо кастует Poof на себя.",
        mc_poof_cursor = "Пуф в курсор",
        mc_poof_cursor_tip = "Пуфает всех готовых Мипо к ближайшему к курсору Мипо и выделяет их.",
        mc_net_cursor = "Сетка в курсор",
        mc_net_cursor_tip = "Кидает Earthbind ближайшим готовым Мипо в точку под курсором.",
        mc_net_spread = "Сетка вокруг",
        mc_net_spread_tip = "Кидает Earthbind в 8 направлениях вокруг курсора.\nПолезно против инвизов.",

        mc_combo_key = "Клавиша комбо",
        mc_combo_key_tip = "Зажми, чтобы захватить врага под курсором. Ручной приказ ненадолго выводит Мипо из комбо.",
        mc_combo_spells = "Способности",
        mc_items_use = "Предметы в комбо",
        mc_cast_guard = "Отмена лишнего каста",
        mc_cast_guard_tip = "Сбрасывает Poof, сетку или предмет, если цель умерла,\nушла блинком или включила БКБ, Lotus, Counterspell или Linken.",
        mc_cast_guard_gear = "Отмена каста",
        mc_cast_guard_manual = "Отменять и ручные касты",
        mc_cast_guard_manual_tip = "Сбрасывает и твои направленные касты во время замаха.",
        mc_preblink = "Пуф перед блинком",
        mc_synergy = "Синергия с Umbrella",
        mc_cb_sync = "Крипблок клонами",
        mc_cb_tip = "Выдели клона и удерживай клавишу Крипблокера.\nВеди курсором. Перед союзными крипами клон тормозит сам.",
        mc_order_trace = "Журнал приказов",
        mc_order_trace_tip = "Запоминает последние 64 приказа твоим Мипо.\nСмена приказов видна в консоли. История в qMCP доступна через get_meepo_order_trace.",
        mc_rescue_trace = "Диагностика спасения",
        mc_rescue_trace_tip = "Пишет в debug.log смену якоря, выбор уклонения и касты Dig.\nПри гибели также пишет недавние приказы, контроль и изменения ХП.",
        mc_synergy_tip = "Уступает Dodger, Killstealer и очереди Humanizer.\nПауза действует только на затронутых Мипо.",
        mc_preblink_tip = "Клоны начинают Poof к Мипо с готовым Blink.\nЕсли урон собьёт Blink, начатые Poof отменятся.",
        mc_net_tp = "Сетка на телепорт",
        mc_net_tp_tip = "Кидает Earthbind в видимого врага, который кастует телепорт.",
        mc_net_channel = "Сетка на ченнел",
        mc_net_channel_tip = "Кидает Earthbind в видимого врага, который держит ченнел.",
        mc_anti_init = "Анти-инициация",
        mc_anti_init_tip = "Кидает Earthbind во врага, который прыгнул блинком к Мипо\nили летит зарядом Spirit Breaker.",
        mc_hit_run = "Удар и отход",
        mc_hit_run_tip = "После удара отводит Мипо перед следующей атакой.",
        mc_fog_time = "Комбо в тумане",
        mc_fog_time_tip = "Сколько продолжать погоню и сетку в последнюю точку.",
        mc_safe_combo = "Умное комбо",
        mc_safe_combo_tip = "Проверяет место приземления и угрозу контроля. По возможности оставляет клона для сетки или отхода. Предпочитает героев иллюзиям.",
        mc_safe_chase = "Ограничить погоню",
        mc_safe_chase_tip = "Останавливает автоматическую погоню под вражескими башнями и у фонтана. Ручные приказы доступны.",
        mc_combo_bkb = "БКБ в комбо",
        mc_combo_bkb_tip = "Жмёт БКБ в комбо, если рядом достаточно врагов или мало HP.",
        mc_combo_bkb_enemies = "БКБ мин. врагов",
        mc_combo_bkb_hp = "БКБ ниже HP",
        mc_linkens = "Сбитие Linken",
        mc_linkens_tip = "Перетащи, чтобы задать порядок сбития Linken's Sphere.",
        mc_target_ring = "Кольцо цели",
        mc_target_ring_tip = "Рисует кольцо и линию к цели комбо.",
        mc_hide_menu = "Прятать HUD при меню",
        mc_hide_menu_tip = "Скрывает панели OpenAI Five, пока открыто меню Umbrella.",
        mc_hud_ctrl = "Двигать HUD с Ctrl",
        mc_hud_ctrl_tip = "Зажми Ctrl для кликов и перетаскивания HUD.",
        mc_combo_mana_warn = "Предупреждать о мане на Poof",
        mc_combo_mana_warn_tip = "Показывает предупреждение, если у клонов не хватает маны на Poof в комбо.",
        mc_mana_no_combo = "У клонов нет маны на Poof (%d/%d)",
        mc_mana_low_combo = "Мало маны на Poof: %d/%d клонов",
        mc_mana_tag_no = "Нет маны на Poof %d/%d",
        mc_mana_tag_low = "Мана на Poof %d/%d",
        mc_combo_opts = "Параметры комбо",
        mc_combo_opts_gear = "Параметры комбо",
        mc_combo_who = "Кто в комбо",
        mc_who_all = "Все Мипо",
        mc_who_sel = "Выбранные Мипо",
        mc_who_nearby = "Все рядом",
        mc_combo_bm = "Раненые не бьют в Blade Mail",
        mc_combo_bm_tip = "Мипо с низким HP не бьют цель под Blade Mail и отходят от неё.",
        mc_combo_poof_dps = "Poof по урону (DPS)",
        mc_combo_poof_dps_tip = "Вплотную жмёт Poof, только если он выгоднее тычек с руки или нужен для сближения.",
        mc_combo_fling = "Цепочка Fling Release",
        mc_combo_fling_tip = "Подбирает здорового Мипо для Fling.\nБросок рассчитан к концу прошлого замедления.",
        mc_combo_main_join = "Пуф главного к клонам",
        mc_combo_main_join_tip = "Разрешает главному Мипо пуфаться на клонов во время комбо.",
        mc_combo_bodyblock = "Стопить цель 1 Мипо",
        mc_combo_bodyblock_tip = "Один свободный здоровый клон забегает вперёд и стопит бегущего врага, пока остальные бьют.",
        mc_preblink_max = "Макс. врагов для Blink",
        mc_preblink_max_tip = "Лимит врагов рядом с целью для Blink.\nПри 5 ограничение отключено.",
        mc_combo_fov = "Радиус от курсора",
        mc_combo_fov_tip = "Максимальное расстояние от курсора\nдо цели в пикселях.",

        mc_save_dig = "Авто-Dig",
        mc_save_dig_gear = "Настройки Dig",
        mc_save_dig_hp = "Порог HP для Dig",
        mc_save_shard = "Авто-Shard",
        mc_save_shard_tip = "Подбирает раненого или обездвиженного Мипо.\nДля броска в безопасную точку включи Fling.",
        mc_save_shard_gear = "Настройки Shard",
        mc_save_shard_hp = "Порог HP для Shard",
        mc_save_poof = "Сейв-Пуф",
        mc_save_one = "1 сейв за тик",
        mc_save_one_tip = "За один тик обрабатывает только самого срочного Мипо.",
        mc_save_poof_tip = "Пуфает к безопасному союзнику или якорю.\nПри резкой потере HP начинает каст раньше.",
        mc_save_poof_gear = "Настройки Poof и ТП",
        mc_save_poof_hp = "Порог HP для Poof и ТП",
        mc_save_who = "Кого спасать через Poof",
        mc_save_who_all = "Всех Мипо",
        mc_save_who_clones = "Только клонов",
        mc_save_who_main = "Только главного",
        mc_save_tp = "Сейв-ТП",
        mc_save_tp_tip = "ТП на базу, если в радиусе 700 нет врагов.\nПорог HP в настройках сейв-Пуфа.",
        mc_save_bkb = "Авто-БКБ",
        mc_save_bkb_tip = "Включает БКБ перед распознанными кастами и летящими станами.\nВ бою может снять сайленс или рут с раненого Мипо.",
        mc_anchor = "Якорь",
        mc_anchor_tip = "Держит клона на фонтане для сейв-Poof.\nВ драке меняет раненых клонов и клонов с низкой маной через фонтан.",
        mc_save_tools = "Средства сейва",
        mc_save_tools_tip = "Disperser, Ethereal Blade, Hurricane Pike,\nEarthbind и Fling.",
        mc_save_dodge = "Развод от AoE",
        mc_save_dodge_tip = "Отводит соседних Мипо, включая выделенных.\nРеагирует на Cursed Crown, Winter's Curse,\nChain Frost, Noxious Plague, Black Hole,\nSoulbind, X Marks и Sticky Bomb.",
        mc_dodger = "Уклонение",
        mc_dx_neutral = "Контроль нейтралов и Рошан",
        mc_dx_neutral_tip = "Umbrella реагирует на топот кентавра, сетку тролля, камень голема и удар Рошана. Blink и Dig остаются за OpenAI Five. От нейтралов OpenAI Five уходит пешком.",
        mc_dx_share = "Согласовать с Umbrella",
        mc_dx_share_tip = "OpenAI Five берёт Dig и включённые правила уклонения. При выходе прежние настройки возвращаются.",
        mc_dodger_tip = "Выводит Мипо из опасной зоны пешком. Защитный Blink и Dig зависят от своих настроек.",
        mc_dx_options = "Отчёт за матч",
        mc_dx = "Уклонение 2.0 | Диагностика",
        mc_dx_tip = "Хранит 64 события матча. Приказ и выход из зоны не гарантируют уклонения.\nУрон учитывается при наличии событий клиента.",
        mc_dx_panel = "Последние решения на экране",
        mc_dx_zones = "Границы угроз и время до удара",
        mc_dx_rules = "От каких заклинаний уходить",
        mc_dx_tip_rules = "Только для уклонений. Остальные механизмы спасения работают отдельно.",
        mc_dx_main = "Запас времени для главного",
        mc_dx_clones = "Запас времени для клонов",
        mc_dx_tip_time = "Дополнительный запас реакции в миллисекундах. Чем он больше, тем меньше времени отводится на выход пешком.",
        mc_dx_dump = "Записать отчёт в debug.log",
        mc_dx_clear = "Сбросить статистику матча",
        mc_dx_title = "Приказы %d   Выходы %d   События урона %s",
        mc_dx_empty = "Событий пока нет",
        mc_dx_unknown = "Источник неизвестен",
        mc_dx_hit = "Урон",
        mc_dx_dead = "Гибель",
        mc_dx_exit = "Вышел из зоны",
        mc_dx_stuck = "Нет движения",
        mc_dx_confirm = "Blink подтверждён",
        mc_dx_miss = "Blink не подтверждён",
        mc_dx_walk = "Выход пешком",
        mc_dx_busy = "Занят",
        mc_dx_control = "Контроль или перенос",
        mc_dx_late = "Опоздал",
        mc_dx_warn = "Предупреждение",
        mc_dx_hold = "Низкий риск",
        mc_dx_cancel = "Отмена Poof",
        mc_dx_wait = "Ожидание",
        mc_dx_block = "Нет безопасного действия",
        mc_dx_root = "Обездвижен",
        mc_dx_far = "Не успевает выйти",
        mc_dx_pos = "Нет точки выхода",
        mc_dx_cosmic = "Цель Cosmic",
        mc_dx_dispel = "Развеивание",
        mc_dodger_options = "Средства уклонения",
        mc_dodger_blink = "Защитный Blink",
        mc_dodger_blink_tip = "Прыгает в безопасную точку, если Мипо не успевает выйти пешком из опасного каста.",

        mc_farm_enable = "Автофарм",
        mc_farm_enable_tip = "Автоматически фармит безопасные лесные кемпы вне комбо.",
        mc_control_tag = "Контроль через ~%.1f с",
        mc_wg = "Windguild",
        mc_wg_tip = "Дополнительные библиотеки клиента для доджей, спасения и фарма. Если метод недоступен, работает обычная логика.",
        mc_wg_opts = "Настройки Windguild",
        mc_wg_prediction = "Прогноз смертельного урона",
        mc_wg_prediction_tip = "Два согласованных прогноза гибели блокируют Poof, если он завершится слишком поздно. Ранний Dig включается отдельно.",
        mc_wg_dig = "Разрешить ранний Dig",
        mc_wg_dig_tip = "Нужны два согласованных прогноза гибели. При быстром падении HP или входящем уроне окно увеличивается с 0,55 до 0,75 с.",
        mc_wg_report = "Проверить методы и записать отчёт",
        mc_wg_summary = "Windguild · найдено %d/%d · вызвано успешно %d · ошибок %d · debug.log",
        mc_wg_lethal = "Риск гибели",
        mc_wg_clock = "Риск %.1f с",
        mc_smart = "Умное спасение",
        mc_smart_tip = "Оценивает урон заклинаний и летящих атак для каждого Мипо.\nПроверяет точку выхода Poof и время на Dig.",
        mc_smart_opts = "Прогноз спасения",
        mc_horizon = "Окно прогноза",
        mc_incoming = "Показывать ожидаемый урон",
        mc_forecast = "Ожидаемый урон",
        mc_smart_order = "Приказ спасения",
        mc_smart_farm = "Автофарм 2.0",
        mc_sf_tip = "Сравнивает риск, золото и опыт. Веса меняются в 15:00. При двух нулях учитывается только золото. GPM всегда показывает золото в минуту.",
        mc_farm_gold_early = "Золото до 15 мин",
        mc_farm_xp_early = "Опыт до 15 мин",
        mc_farm_gold_late = "Золото с 15 мин",
        mc_farm_xp_late = "Опыт с 15 мин",
        mc_risk_weight = "Штраф за риск",
        mc_risk_map = "Риск на метках лагерей",
        mc_risk_hint = "Красный означает опасность. Оранжевый означает, что рядом видели врагов. Число показывает оценку риска от 0 до 100.",
        mc_farm_est = "Прогноз GPM над Мипо",
        mc_farm_camp_gold = "Лагерь ~%dз",
        mc_farm_wave_gold = "Линия ~%dз",
        mc_farm_heal = "На лечение",
        mc_farm_flee = "Отступление",
        mc_farm_wait = "Ждёт безопасный путь",
        mc_sf_hp = "Отход при низком HP",
        mc_dmg_tag = "~%d урона · %.1f с",
        mc_farm_gear = "Настройки фарма",
        mc_farm_key = "Клавиша автофарма",
        mc_farm_key_tip = "Включает и выключает автофарм.",
        mc_farm_waves = "Фарм безопасных волн",
        mc_farm_waves_tip = "Забирает вражеские пачки крипов у союзных вышек, когда рядом нет врагов.",
        mc_farm_wave_hp = "Предпочитать волны ниже HP",
        mc_farm_wave_hp_tip = "Предпочитает волны дальним кемпам, если HP ниже этого значения.",
        mc_farm_who = "Кто фармит",
        mc_farm_clones = "Только клоны",
        mc_farm_unsel = "Невыбранные Мипо",
        mc_farm_all = "Все Мипо",
        mc_farm_poof = "Poof для урона по крипам",
        mc_farm_guard = "Беречь Poof для спасения",
        mc_farm_guard_tip = "Сохраняет ману на один Poof. Не тратит его на фарм, если враги приближаются или недавно пропали рядом.",
        mc_farm_low_mp = "Мало маны",
        mc_farm_gank = "Антиганк при фарме",
        mc_farm_gank_tip = "Считает врагов, пропавших на 0,4 с рядом с Мипо или целью фарма. Возвращение засчитывает после 2 с видимости. Тревога длится до 10 с.",
        mc_farm_gank_count = "Врагов вне мида",
        mc_farm_gank_mid = "Врагов на миде",
        mc_farm_gank_mid_tip = "Мид определяется приблизительно по центральной диагонали карты.",
        mc_farm_gank_radius = "Радиус антиганка",
        mc_farm_gank_window = "За сколько секунд",
        mc_farm_mana = "Запас маны под Poof",
        mc_farm_mana_tip = "Минимальный % маны, который должен остаться после фарм-Пуфа.",
        mc_farm_keep_poofs = "Запас пуфов под комбо",
        mc_farm_keep_poofs_tip = "Всегда оставляет ману минимум на столько пуфов после фарма.",
        mc_farm_poof_out = "Пуф с фонтана после хила",
        mc_farm_poof_out_tip = "После отхила на базе пуфается к безопасному союзнику вместо долгой пробежки.",
        mc_farm_stack = "Автостак лагерей",
        mc_farm_stack_tip = "Рассчитывает время отвода по зоне спавна, скорости юнитов и замаху. Сравнивает стак с зачисткой и переходом в другой лагерь.",
        mc_farm_ancients = "Фармить древних",
        mc_farm_ancients_tip = "Разрешить клонам фармить лагеря древних крипов.",
        mc_farm_enemy_jg = "Фармить чужой лес",
        mc_farm_enemy_jg_tip = "Разрешить клонам заходить в безопасные лагеря на стороне врага.",
        mc_farm_runes = "Подбирать руны",
        mc_farm_runes_tip = "Фармящие клоны автоматически подбирают безопасные руны поблизости.",
        mc_farm_markers = "Метки кемпов (клик вкл/выкл)",
        mc_farm_markers_tip = "Показывает номера Мипо и диапазон золота за видимых крипов лагеря. Зажми Alt и наведи курсор на метку, чтобы увидеть золото за каждого крипа. Клик включает или выключает лагерь.",

        mc_pick_low = "Мин. HP",
        mc_pick_low_tip = "Выделяет доступного Мипо с наименьшим % HP.\nНе отдаёт приказов и не применяет способности.",
        mc_gather_weak = "Пуф к слабому",
        mc_gather_weak_tip = "Все свободные Мипо делают Poof на клона с наименьшим % HP.",
        mc_gather_anchor = "Пуф к якорю",
        mc_gather_anchor_tip = "Все свободные Мипо делают Poof на якоря у фонтана.",
        mc_cancel_poofs = "Стоп Poof",
        mc_cancel_poofs_tip = "Отдаёт STOP всем Мипо, которые кастуют Poof.",
        mc_select_free = "Свободные",
        mc_select_free_tip = "Выделяет всех Мипо, которые не кастуют, не спасаются и не являются якорем.",
        mc_all_home = "Все домой",
        mc_all_home_tip = "Все свободные Мипо делают Poof на якоря или TP домой.",
        mc_bind_low = "OpenAI Five: Выбрать минимум HP",
        mc_hud_alt = "Клики только с Alt",
        mc_hud_alt_tip = "Зажми Alt для кликов и перетаскивания HUD.\nДействует и на метки кемпов.",
        mc_hud_tips = "Подсказки HUD",
        mc_hud_tips_tip = "Наведи на строку, чтобы увидеть HP, ману и действие.",
        mc_farm_restore = "Включить все кемпы",
        mc_farm_restore_tip = "Снимает ручные запреты на кемпы в этом матче.",
        mc_seconds = "%d с",
        mc_hud_enable = "Панель Мипо",
        mc_hud_enable_tip = "Здоровье, мана и перезарядки\nглавного Мипо и клонов.",
        mc_hud_gear = "Оформление HUD",
        mc_pro_layout = "Тактический HUD",
        mc_pro_drag = "Перетащи заголовок, чтобы переместить панель",
        mc_pro_weak = "Выбрать доступного Мипо с наименьшим процентом HP",
        mc_pro_focus = "Мин. HP",
        mc_pro_reset = "Сбросить позицию тактической панели",
        mc_pro_x = "Тактический HUD X (0 = авто)",
        mc_pro_y = "Тактический HUD Y (0 = авто)",
        mc_pro_labels = "Оставить метки над героями",
        mc_pro_labels_tip = "Дублирует текст фарма и угроз над Мипо. Номера и полоски Poof настраиваются отдельно.",
        mc_pro_idle = "Готов",
        mc_pro_manual = "Вручную",
        mc_pro_external = "Внешний",
        mc_pro_attack = "Атака",
        mc_pro_move = "Движение",
        mc_pro_combo = "Комбо",
        mc_pro_anchor = "Якорь",
        mc_field_cover = "Якорь в тылу",
        mc_pro_dodge = "Уход",
        mc_pro_save = "Спасение",
        mc_pro_farm = "Лес",
        mc_pro_wave = "Линия",
        mc_pro_pull = "Стак",
        mc_pro_regen = "Лечение",
        mc_pro_back = "Отход",
        mc_pro_wait = "Ожидание",
        mc_pro_cc = "Контроль",
        mc_spawn_guard = "Защита фонтана",
        mc_blocking = "Блок",
        mc_guide = "Курсор",
        mc_pro_dead = "Возрождение через %d с",
        mc_pro_hit = "~%d урона",
        mc_pro_cast = "Каст",
        mc_pro_control = "Контроль",
        mc_pro_empty = "Нет цели",
        mc_hud_layout = "Стиль панели",
        mc_hud_dock = "Список рядом с портретами Dota",
        mc_hud_dock_tip = "Показывает HP, ману и КД рядом с портретами.",
        mc_hud_layout_tip = "Портреты Dota, тактический HUD, колонки, вертикальный или компактный список.",
        mc_hud_dota = "Портреты Dota",
        mc_hud_cols = "Колонки (горизонтально)",
        mc_hud_rows = "Список (вертикально)",
        mc_hud_compact = "Компактный список",
        mc_hud_scale = "Размер панели",
        mc_hud_x = "Положение X",
        mc_hud_y = "Положение Y",
        mc_hud_head_nums = "Цифры над головой Мипо",
        mc_hud_head_nums_tip = "Показывает небольшие цифры (1-5) рядом с полосой HP каждого Мипо.",
        mc_hud_head_poof = "Полоска КД Poof над головой",
        mc_hud_head_poof_tip = "Рисует мини-полоску перезарядки Poof под цифрой каждого Мипо.",
        mc_perf_enable = "Замер времени",
        mc_perf_tip = "Среднее и пик времени HUD и обновления.\nРаботает и с выключенной панелью.",
        mc_perf_hud = "HUD",
        mc_perf_update = "Обновление",
        mc_perf_format = "%s  %.2f мс сред.  %.2f мс пик",
        mc_perf_wait = "%s  собираю замеры",
        mc_perf_hidden = "HUD  выключен",
        mc_perf_forecast = "Прогноз",
        mc_perf_save = "Спасение",
        mc_perf_farm = "Фарм",
        mc_perf_world = "Обзор",
        mc_perf_dodger = "Уклонение",
        mc_perf_detail = "%s  %.2f мс",
        mc_hint_damage = "Ожидается ~%d урона, первый удар через %.1f с",
        mc_hint_control = "Контроль через %.1f с",
        mc_hint_target = "У цели %.0f%% здоровья",
        mc_perf_unavailable = "Таймер недоступен",
        mc_perf_fallback = "Приблизительный замер (os.clock)",

        mc_hud_tip_all = "Выбрать доступных Мипо, кроме якоря",
        mc_hud_tip_farm_on = "Автофарм: ВКЛ",
        mc_hud_tip_farm_off = "Автофарм: ВЫКЛ",
        mc_hud_tip_anchor_on = "Якорь на фонтане: ВКЛ",
        mc_hud_tip_anchor_off = "Якорь на фонтане: ВЫКЛ",
        mc_hud_tip_layout = "Переключить раскладку HUD",

        mc_bind_combo = "OpenAI Five: Комбо",
        mc_bind_gather = "OpenAI Five: Пуф к выбранному",
        mc_bind_self = "OpenAI Five: Пуф на себя",
        mc_bind_farm = "OpenAI Five: Автофарм",
        mc_bind_poof_cur = "OpenAI Five: Пуф всеми к курсору",
        mc_bind_net_cur = "OpenAI Five: Сетка в курсор",
    },
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local ui = {}
ui.updater = {}
local Utils = {}
local Panel = {}
local Settings = { net_stats = {} }
local Controls = {}
local Unit = {}
local Orders = {}
local Rescue = {}
local Combat = {}
local Forecast = {}
local Farm = {}
local Block = {}
local Trace = {}
local Dodge = {}
local DodgeStats = {}
local Windguild = {}
local SafeguardRules = {
    meta = {
        generated = "2026-12-30",
        source = "db.json db.dodger.* + localizer/ru.json + gui.json (Safeguard conditions) + Dota 2 localization",
        menu_migrated_to_safeguard = 2,
        threats = 361,
        threats_enabled = 264,
        dodges = 192,
        priority = 35,
    },
    modes = { off = 0, lethal = 1, always = 2 },
    ui = {
        safeguard = "Уклонение",
        my_dodges = "Общие настройки",
        heroes_abilities = "Способности героев",
        dangerous_items = "Опасные предметы",
        other_abilities = "Прочие способности",
        always = "Использовать всегда",
        only_lethal = "Только летальный урон",
        off = "Выкл",
        chance_of_dodge = "Шанс уклонения",
        min_damage_to_dodge = "Минимальный урон для уклонения",
        dont_interrupt_channelling = "Не прерывать поддерживаемые способности",
        use_only_one_dodge = "Только один способ уклонения",
    },
    conditions = {
        enabled = true,
        chance_of_dodge = 100,
        min_damage_to_dodge = 1,
        dont_interrupt_channelling = true,
        use_only_one_dodge = true,
        shadowraze_min_stacks = 0,
    },
    dodge_options = {
        bkb_aegis = { item_aegis = false, skeleton_king_reincarnation = false },
        bkb_enemies = 1,
        bkb_ignore_non_piercing = false,
        blink_dir = 2,
        ember_mindist = 200,
        eul_in_bkb = false,
        invoker_precast = true,
        move_keep_silences = false,
        move_keep_spells = {
            ancient_apparition_ice_blast = true,
            batrider_flamebreak = false,
            hoodwink_sharpshooter = true,
            invoker_sun_strike = false,
            oracle_fortunes_end = false,
            queenofpain_sonic_wave = true,
            slark_pounce = false,
            witch_doctor_maledict = false,
        },
        move_non_cc_minute = 0,
        move_non_cc_mode = 1,
        storm_disjoint = true,
        storm_max_dist = 800,
        storm_min_mana = 0,
    },
    priority = { "item_quelling_blade", "by_move", "meepo_petrify", "item_ghost", "item_ethereal_blade", "item_blink", "item_disperser", "item_harpoon", "item_polliwog_charm", "item_black_king_bar", "item_guardian_greaves", "item_metamorphic_mandible", "item_idol_of_screeauk", "invoker_ghost_walk", "item_crellas_crozier", "item_wind_waker", "item_manta", "item_cyclone", "item_heavy_blade", "item_satanic", "item_armlet", "item_blade_mail", "omniknight_martyr", "item_bottle", "pudge_flesh_heap", "item_smoke_of_deceit", "obsidian_destroyer_astral_imprisonment", "obsidian_destroyer_objurgation", "item_faerie_fire", "item_sheepstick", "item_flicker", "oracle_fates_edict", "oracle_false_promise", "antimage_blink", "antimage_counterspell" },
    custom_priority = {
        bex_cosmic_horrors = { "by_move", "item_blink", "meepo_petrify", "item_ghost", "item_ethereal_blade", "item_disperser", "item_harpoon", "item_polliwog_charm", "item_black_king_bar", "item_guardian_greaves", "item_metamorphic_mandible", "item_idol_of_screeauk", "invoker_ghost_walk", "item_crellas_crozier", "item_wind_waker", "item_manta", "item_cyclone", "item_heavy_blade", "item_satanic", "item_armlet", "item_blade_mail", "omniknight_martyr", "item_bottle", "pudge_flesh_heap", "item_smoke_of_deceit", "obsidian_destroyer_astral_imprisonment", "obsidian_destroyer_objurgation" },
        bex_eldritch_grasp = { "item_blink", "meepo_petrify", "item_ghost", "item_harpoon", "item_black_king_bar", "item_guardian_greaves", "item_metamorphic_mandible", "item_idol_of_screeauk", "invoker_ghost_walk", "item_crellas_crozier", "item_wind_waker", "item_manta", "item_cyclone", "item_heavy_blade", "item_satanic", "item_armlet", "item_blade_mail", "omniknight_martyr", "item_bottle", "pudge_flesh_heap", "item_smoke_of_deceit", "obsidian_destroyer_astral_imprisonment", "obsidian_destroyer_objurgation" },
    },
    dodge_stats = { {
            name = "void_spirit_astral_step",
            label = "Astral Step",
            id = "Astral Step",
            icon = "panorama/images/spellicons/void_spirit_astral_step_png.vtex_c",
        }, {
            name = "earthshaker_fissure",
            label = "Fissure",
            id = "Fissure",
            icon = "panorama/images/spellicons/earthshaker_fissure_png.vtex_c",
        }, {
            name = "earthshaker_enchant_totem",
            label = "Enchant Totem",
            id = "Aftershock",
            icon = "panorama/images/spellicons/earthshaker_enchant_totem_png.vtex_c",
        }, {
            name = "queenofpain_sonic_wave",
            label = "Sonic Wave",
            id = "Sonic Wave",
            icon = "panorama/images/spellicons/queenofpain_sonic_wave_png.vtex_c",
        }, {
            name = "lina_light_strike_array",
            label = "Light Strike Array",
            id = "Light Strike Array",
            icon = "panorama/images/spellicons/lina_light_strike_array_png.vtex_c",
        }, {
            name = "lina_dragon_slave",
            label = "Dragon Slave",
            id = "Dragon Slave",
            icon = "panorama/images/spellicons/lina_dragon_slave_png.vtex_c",
        }, {
            name = "lina_laguna_blade",
            label = "Laguna Blade",
            id = "Laguna Blade",
            icon = "panorama/images/spellicons/lina_laguna_blade_png.vtex_c",
        }, {
            name = "dark_willow_terrorize",
            label = "Terrorize",
            id = "Terrorize",
            icon = "panorama/images/spellicons/dark_willow_terrorize_png.vtex_c",
        }, {
            name = "dark_willow_bramble_maze",
            label = "Bramble Maze",
            id = "Bramble Maze",
            icon = "panorama/images/spellicons/dark_willow_bramble_maze_png.vtex_c",
        }, {
            name = "legion_commander_duel",
            label = "Duel",
            id = "Duel",
            icon = "panorama/images/spellicons/legion_commander_duel_png.vtex_c",
        }, {
            name = "legion_commander_overwhelming_odds",
            label = "Overwhelming Odds",
            id = "Overwhelming Odds",
            icon = "panorama/images/spellicons/legion_commander_overwhelming_odds_png.vtex_c",
        }, {
            name = "jakiro_ice_path",
            label = "Ice Path",
            id = "Ice Path",
            icon = "panorama/images/spellicons/jakiro_ice_path_png.vtex_c",
        }, {
            name = "lion_impale",
            label = "Earth Spike",
            id = "Earth Spike",
            icon = "panorama/images/spellicons/lion_impale_png.vtex_c",
        }, {
            name = "bex_cosmic_horrors",
            label = "Cosmic Horrors",
            id = "Cosmic Horrors",
            icon = "panorama/images/spellicons/bex_cosmic_horrors_png.vtex_c",
        }, {
            name = "bex_howling_mass",
            label = "The Howling Mass",
            id = "The Howling Mass",
            icon = "panorama/images/spellicons/bex_howling_mass_png.vtex_c",
        }, {
            name = "earthshaker_echo_slam",
            label = "Echo Slam",
            id = "Echo Slam",
            icon = "panorama/images/spellicons/earthshaker_echo_slam_png.vtex_c",
        }, {
            name = "dark_willow_cursed_crown",
            label = "Cursed Crown",
            id = "Cursed Crown",
            icon = "panorama/images/spellicons/dark_willow_cursed_crown_png.vtex_c",
        }, {
            name = "vengefulspirit_magic_missile",
            label = "Magic Missile",
            id = "Magic Missile",
            icon = "panorama/images/spellicons/vengefulspirit_magic_missile_png.vtex_c",
        }, {
            name = "sven_storm_bolt",
            label = "Storm Hammer",
            id = "Storm Hammer",
            icon = "panorama/images/spellicons/sven_storm_bolt_png.vtex_c",
        }, {
            name = "skeleton_king_hellfire_blast",
            label = "Wraithfire Blast",
            id = "Wraithfire Blast",
            icon = "panorama/images/spellicons/skeleton_king_hellfire_blast_png.vtex_c",
        }, {
            name = "chaos_knight_chaos_bolt",
            label = "Chaos Bolt",
            id = "Chaos Bolt",
            icon = "panorama/images/spellicons/chaos_knight_chaos_bolt_png.vtex_c",
        }, {
            name = "alchemist_unstable_concoction_throw",
            label = "Unstable Concoction Throw",
            id = "Unstable Concoction",
            icon = "panorama/images/spellicons/alchemist_unstable_concoction_throw_png.vtex_c",
        }, {
            name = "queenofpain_scream_of_pain",
            label = "Scream Of Pain",
            id = "Scream of Pain",
            icon = "panorama/images/spellicons/queenofpain_scream_of_pain_png.vtex_c",
        }, {
            name = "queenofpain_shadow_strike",
            label = "Shadow Strike",
            id = "Shadow Strike",
            icon = "panorama/images/spellicons/queenofpain_shadow_strike_png.vtex_c",
        } },
    managed = { { "dodges_values", "meepo_petrify" }, { "dangerous_values", "item_orchid", 2, "items" }, { "dodges_values", "item_blink", 0 }, { "dodges_values", "by_move", 2 }, { "dangerous_values", "centaur_khan_war_stomp", 2 }, { "dangerous_values", "dark_troll_warlord_ensnare", 2 }, { "dangerous_values", "mud_golem_hurl_boulder", 2 }, { "dangerous_values", "roshan_slam", 2 }, { "dangerous_values", "ogre_bruiser_ogre_smash", 0 }, { "dangerous_values", "alchemist_unstable_concoction_throw" }, { "dangerous_values", "bex_cosmic_horrors" }, { "dangerous_values", "bex_howling_mass" }, { "dangerous_values", "chaos_knight_chaos_bolt" }, { "dangerous_values", "dark_willow_bramble_maze" }, { "dangerous_values", "dark_willow_cursed_crown" }, { "dangerous_values", "dark_willow_terrorize" }, { "dangerous_values", "earthshaker_echo_slam" }, { "dangerous_values", "earthshaker_enchant_totem" }, { "dangerous_values", "earthshaker_fissure" }, { "dangerous_values", "eimermole_miners_slam", 0 }, { "dangerous_values", "jakiro_ice_path" }, { "dangerous_values", "legion_commander_duel" }, { "dangerous_values", "legion_commander_overwhelming_odds" }, { "dangerous_values", "lina_dragon_slave" }, { "dangerous_values", "lina_laguna_blade" }, { "dangerous_values", "lina_light_strike_array" }, { "dangerous_values", "lion_impale" }, { "dangerous_values", "ogre_seal_flop", 0 }, { "dangerous_values", "queenofpain_scream_of_pain" }, { "dangerous_values", "queenofpain_shadow_strike" }, { "dangerous_values", "queenofpain_sonic_wave" }, { "dangerous_values", "radigull_eggstremism", 0 }, { "dangerous_values", "skeleton_king_hellfire_blast" }, { "dangerous_values", "sven_storm_bolt" }, { "dangerous_values", "vengefulspirit_magic_missile" }, { "dangerous_values", "void_spirit_astral_step" } },
    threats = {
        abaddon_aphotic_shield = { mode = "always", raw = 2, kind = "hero", label = "Aphotic Shield", hero = "npc_dota_hero_abaddon" },
        abaddon_death_coil = { mode = "always", raw = 2, kind = "hero", label = "Mist Coil", hero = "npc_dota_hero_abaddon" },
        abyssal_underlord_pit_of_malice = { mode = "off", raw = 0, kind = "hero", label = "Pit of Malice", hero = "npc_dota_hero_abyssal_underlord" },
        alchemist_unstable_concoction_throw = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Unstable Concoction Throw",
            hero = "npc_dota_hero_alchemist",
            in_dodge_stats = true,
        },
        ancient_apparition_chilling_touch = { mode = "off", raw = 0, kind = "hero", label = "Chilling Touch", hero = "npc_dota_hero_ancient_apparition" },
        ancient_apparition_cold_feet = { mode = "always", raw = 2, kind = "hero", label = "Cold Feet", hero = "npc_dota_hero_ancient_apparition" },
        ancient_apparition_ice_blast = { mode = "always", raw = 2, kind = "hero", label = "Ice Blast", hero = "npc_dota_hero_ancient_apparition" },
        antimage_blink = { mode = "off", raw = 0, kind = "hero", label = "Blink", hero = "npc_dota_hero_antimage" },
        antimage_mana_void = { mode = "always", raw = 2, kind = "hero", label = "Mana Void", hero = "npc_dota_hero_antimage" },
        arc_warden_flux = { mode = "always", raw = 2, kind = "hero", label = "Flux", hero = "npc_dota_hero_arc_warden" },
        arc_warden_spark_wraith = { mode = "off", raw = 0, kind = "hero", label = "Spark Wraith", hero = "npc_dota_hero_arc_warden" },
        axe_battle_hunger = { mode = "off", raw = 0, kind = "hero", label = "Battle Hunger", hero = "npc_dota_hero_axe" },
        axe_berserkers_call = { mode = "always", raw = 2, kind = "hero", label = "Berserker's Call", hero = "npc_dota_hero_axe" },
        axe_culling_blade = { mode = "always", raw = 2, kind = "hero", label = "Culling Blade", hero = "npc_dota_hero_axe" },
        bane_brain_sap = { mode = "always", raw = 2, kind = "hero", label = "Brain Sap", hero = "npc_dota_hero_bane" },
        bane_enfeeble = { mode = "off", raw = 0, kind = "hero", label = "Enfeeble", hero = "npc_dota_hero_bane" },
        bane_fiends_grip = { mode = "always", raw = 2, kind = "hero", label = "Fiend's Grip", hero = "npc_dota_hero_bane" },
        bane_nightmare = { mode = "always", raw = 2, kind = "hero", label = "Nightmare", hero = "npc_dota_hero_bane" },
        batrider_flamebreak = { mode = "always", raw = 2, kind = "hero", label = "Flamebreak", hero = "npc_dota_hero_batrider" },
        batrider_flaming_lasso = { mode = "always", raw = 2, kind = "hero", label = "Flaming Lasso", hero = "npc_dota_hero_batrider" },
        beastmaster_primal_roar = { mode = "always", raw = 2, kind = "hero", label = "Primal Roar", hero = "npc_dota_hero_beastmaster" },
        beastmaster_wild_axes = { mode = "off", raw = 0, kind = "hero", label = "Wild Axes", hero = "npc_dota_hero_beastmaster" },
        bex_cosmic_horrors = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Cosmic Horrors",
            hero = "npc_dota_hero_bex",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        bex_eldritch_grasp = { mode = "always", raw = 2, kind = "hero", label = "Eldritch Grasp", hero = "npc_dota_hero_bex" },
        big_thunder_lizard_slam = { mode = "off", raw = 0, kind = "other", label = "Slam", unit = "npc_dota_neutral_big_thunder_lizard" },
        black_dragon_fireball = { mode = "off", raw = 0, kind = "other", label = "Searing Swoop", unit = "npc_dota_neutral_black_dragon" },
        bloodseeker_blood_bath = { mode = "always", raw = 2, kind = "hero", label = "Blood Rite", hero = "npc_dota_hero_bloodseeker" },
        bloodseeker_rupture = { mode = "always", raw = 2, kind = "hero", label = "Rupture", hero = "npc_dota_hero_bloodseeker" },
        bounty_hunter_shuriken_toss = { mode = "always", raw = 2, kind = "hero", label = "Shuriken Toss", hero = "npc_dota_hero_bounty_hunter" },
        bounty_hunter_track = { mode = "off", raw = 0, kind = "hero", label = "Track", hero = "npc_dota_hero_bounty_hunter" },
        bounty_hunter_wind_walk = { mode = "always", raw = 2, kind = "hero", label = "Shadow Walk", hero = "npc_dota_hero_bounty_hunter" },
        brewmaster_cinder_brew = { mode = "off", raw = 0, kind = "hero", label = "Cinder Brew", hero = "npc_dota_hero_brewmaster" },
        brewmaster_earth_hurl_boulder = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Hurl Boulder",
            hero = "npc_dota_hero_brewmaster",
            unit = "npc_dota_brewmaster_earth_1",
        },
        brewmaster_storm_cyclone = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Cyclone",
            hero = "npc_dota_hero_brewmaster",
            unit = "npc_dota_brewmaster_storm_1",
        },
        brewmaster_thunder_clap = { mode = "always", raw = 2, kind = "hero", label = "Thunder Clap", hero = "npc_dota_hero_brewmaster" },
        bristleback_hairball = { mode = "off", raw = 0, kind = "hero", label = "Hairball", hero = "npc_dota_hero_bristleback" },
        bristleback_viscous_nasal_goo = { mode = "off", raw = 0, kind = "hero", label = "Viscous Nasal Goo", hero = "npc_dota_hero_bristleback" },
        broodmother_spawn_spiderlings = { mode = "always", raw = 2, kind = "hero", label = "Spawn Spiderlings", hero = "npc_dota_hero_broodmother" },
        centaur_double_edge = { mode = "always", raw = 2, kind = "hero", label = "Double Edge", hero = "npc_dota_hero_centaur" },
        centaur_hoof_stomp = { mode = "always", raw = 2, kind = "hero", label = "Hoof Stomp", hero = "npc_dota_hero_centaur" },
        centaur_khan_war_stomp = { mode = "off", raw = 0, kind = "other", label = "War Stomp", unit = "npc_dota_neutral_centaur_khan" },
        chaos_knight_armageddon = { mode = "off", raw = 0, kind = "hero", label = "Ahead, Armageddon", hero = "npc_dota_hero_chaos_knight" },
        chaos_knight_chaos_bolt = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Chaos Bolt",
            hero = "npc_dota_hero_chaos_knight",
            in_dodge_stats = true,
        },
        chaos_knight_reality_rift = { mode = "always", raw = 2, kind = "hero", label = "Reality Rift", hero = "npc_dota_hero_chaos_knight" },
        chen_penitence = { mode = "off", raw = 0, kind = "hero", label = "Penitence", hero = "npc_dota_hero_chen" },
        clinkz_tar_bomb = { mode = "off", raw = 0, kind = "hero", label = "Tar Bomb", hero = "npc_dota_hero_clinkz" },
        crystal_maiden_crystal_nova = { mode = "always", raw = 2, kind = "hero", label = "Crystal Nova", hero = "npc_dota_hero_crystal_maiden" },
        crystal_maiden_frostbite = { mode = "always", raw = 2, kind = "hero", label = "Frostbite", hero = "npc_dota_hero_crystal_maiden" },
        dark_seer_ion_shell = { mode = "off", raw = 0, kind = "hero", label = "Ion Shell", hero = "npc_dota_hero_dark_seer" },
        dark_seer_normal_punch = { mode = "always", raw = 2, kind = "hero", label = "Normal Punch", hero = "npc_dota_hero_dark_seer" },
        dark_seer_vacuum = { mode = "always", raw = 2, kind = "hero", label = "Vacuum", hero = "npc_dota_hero_dark_seer" },
        dark_troll_warlord_ensnare = { mode = "off", raw = 0, kind = "other", label = "Ensnare", unit = "npc_dota_neutral_dark_troll" },
        dark_willow_bedlam = { mode = "off", raw = 0, kind = "hero", label = "Bedlam", hero = "npc_dota_hero_dark_willow" },
        dark_willow_bramble_maze = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Bramble Maze",
            hero = "npc_dota_hero_dark_willow",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        dark_willow_cursed_crown = {
            mode = "off",
            raw = 0,
            kind = "hero",
            label = "Cursed Crown",
            hero = "npc_dota_hero_dark_willow",
            in_dodge_stats = true,
        },
        dark_willow_shadow_realm = { mode = "always", raw = 2, kind = "hero", label = "Shadow Realm", hero = "npc_dota_hero_dark_willow" },
        dark_willow_terrorize = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Terrorize",
            hero = "npc_dota_hero_dark_willow",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        dawnbreaker_celestial_hammer = { mode = "off", raw = 0, kind = "hero", label = "Celestial Hammer", hero = "npc_dota_hero_dawnbreaker" },
        dawnbreaker_fire_wreath = { mode = "always", raw = 2, kind = "hero", label = "Starbreaker", hero = "npc_dota_hero_dawnbreaker" },
        dawnbreaker_solar_guardian = { mode = "always", raw = 2, kind = "hero", label = "Solar Guardian", hero = "npc_dota_hero_dawnbreaker" },
        dazzle_poison_touch = { mode = "always", raw = 2, kind = "hero", label = "Poison Touch", hero = "npc_dota_hero_dazzle" },
        death_prophet_carrion_swarm = { mode = "always", raw = 2, kind = "hero", label = "Crypt Swarm", hero = "npc_dota_hero_death_prophet" },
        death_prophet_silence = { mode = "always", raw = 2, kind = "hero", label = "Silence", hero = "npc_dota_hero_death_prophet" },
        death_prophet_spirit_siphon = { mode = "always", raw = 2, kind = "hero", label = "Spirit Siphon", hero = "npc_dota_hero_death_prophet" },
        disruptor_glimpse = { mode = "always", raw = 2, kind = "hero", label = "Glimpse", hero = "npc_dota_hero_disruptor" },
        disruptor_static_storm = { mode = "always", raw = 2, kind = "hero", label = "Static Storm", hero = "npc_dota_hero_disruptor" },
        disruptor_thunder_strike = { mode = "off", raw = 0, kind = "hero", label = "Thunder Strike", hero = "npc_dota_hero_disruptor" },
        doom_bringer_doom = { mode = "always", raw = 2, kind = "hero", label = "Doom", hero = "npc_dota_hero_doom_bringer" },
        doom_bringer_infernal_blade = { mode = "always", raw = 2, kind = "hero", label = "Infernal Blade", hero = "npc_dota_hero_doom_bringer" },
        dragon_knight_breathe_fire = { mode = "always", raw = 2, kind = "hero", label = "Breathe Fire", hero = "npc_dota_hero_dragon_knight" },
        dragon_knight_dragon_tail = { mode = "always", raw = 2, kind = "hero", label = "Dragon Tail", hero = "npc_dota_hero_dragon_knight" },
        drow_ranger_wave_of_silence = { mode = "always", raw = 2, kind = "hero", label = "Gust", hero = "npc_dota_hero_drow_ranger" },
        earth_spirit_boulder_smash = { mode = "always", raw = 2, kind = "hero", label = "Boulder Smash", hero = "npc_dota_hero_earth_spirit" },
        earth_spirit_geomagnetic_grip = { mode = "always", raw = 2, kind = "hero", label = "Geomagnetic Grip", hero = "npc_dota_hero_earth_spirit" },
        earth_spirit_magnetize = { mode = "always", raw = 2, kind = "hero", label = "Magnetize", hero = "npc_dota_hero_earth_spirit" },
        earth_spirit_rolling_boulder = { mode = "always", raw = 2, kind = "hero", label = "Rolling Boulder", hero = "npc_dota_hero_earth_spirit" },
        earthshaker_echo_slam = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Echo Slam",
            hero = "npc_dota_hero_earthshaker",
            in_dodge_stats = true,
        },
        earthshaker_enchant_totem = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Enchant Totem",
            hero = "npc_dota_hero_earthshaker",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        earthshaker_fissure = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Fissure",
            hero = "npc_dota_hero_earthshaker",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        eimermole_miners_slam = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Miner's Slam",
            unit = "npc_dota_neutral_eimermole_foreman",
            in_dodge_spells = true,
        },
        elder_titan_earth_splitter = { mode = "always", raw = 2, kind = "hero", label = "Earth Splitter", hero = "npc_dota_hero_elder_titan" },
        elder_titan_echo_stomp = { mode = "always", raw = 2, kind = "hero", label = "Echo Stomp", hero = "npc_dota_hero_elder_titan" },
        ember_spirit_activate_fire_remnant = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Activate Fire Remnant",
            hero = "npc_dota_hero_ember_spirit",
        },
        ember_spirit_searing_chains = { mode = "always", raw = 2, kind = "hero", label = "Searing Chains", hero = "npc_dota_hero_ember_spirit" },
        enchantress_enchant = { mode = "always", raw = 2, kind = "hero", label = "Enchant", hero = "npc_dota_hero_enchantress" },
        enchantress_impetus = { mode = "off", raw = 0, kind = "hero", label = "Impetus", hero = "npc_dota_hero_enchantress" },
        enigma_black_hole = { mode = "always", raw = 2, kind = "hero", label = "Black Hole", hero = "npc_dota_hero_enigma" },
        enigma_malefice = { mode = "always", raw = 2, kind = "hero", label = "Malefice", hero = "npc_dota_hero_enigma" },
        enraged_wildkin_tornado = { mode = "off", raw = 0, kind = "other", label = "Tornado", unit = "npc_dota_neutral_wildkin" },
        faceless_void_chronosphere = { mode = "always", raw = 2, kind = "hero", label = "Chronosphere", hero = "npc_dota_hero_faceless_void" },
        faceless_void_time_dilation = { mode = "off", raw = 0, kind = "hero", label = "Time Dilation", hero = "npc_dota_hero_faceless_void" },
        faceless_void_time_walk = { mode = "off", raw = 0, kind = "hero", label = "Time Walk", hero = "npc_dota_hero_faceless_void" },
        fel_beast_haunt = { mode = "off", raw = 0, kind = "other", label = "Vex", unit = "npc_dota_neutral_fel_beast" },
        frogmen_arm_of_the_deep = { mode = "off", raw = 0, kind = "other", label = "Arm of the Deep", unit = "npc_dota_neutral_froglet" },
        frogmen_congregation_of_the_deep = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Congregations of the Deep",
            unit = "npc_dota_neutral_ancient_frog",
        },
        frogmen_tendrils_of_the_deep = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Tendrils of the Deep",
            unit = "npc_dota_neutral_grown_frog",
        },
        furion_sprout = { mode = "off", raw = 0, kind = "hero", label = "Sprout", hero = "npc_dota_hero_furion" },
        giant_wolf_intimidate = { mode = "off", raw = 0, kind = "other", label = "Intimidate", unit = "npc_dota_neutral_giant_wolf" },
        grimstroke_dark_artistry = { mode = "always", raw = 2, kind = "hero", label = "Stroke of Fate", hero = "npc_dota_hero_grimstroke" },
        grimstroke_dark_portrait = { mode = "always", raw = 2, kind = "hero", label = "Dark Portrait", hero = "npc_dota_hero_grimstroke" },
        grimstroke_ink_creature = { mode = "always", raw = 2, kind = "hero", label = "Phantom's Embrace", hero = "npc_dota_hero_grimstroke" },
        grimstroke_soul_chain = { mode = "always", raw = 2, kind = "hero", label = "Soulbind", hero = "npc_dota_hero_grimstroke" },
        grimstroke_spirit_walk = { mode = "always", raw = 2, kind = "hero", label = "Ink Swell", hero = "npc_dota_hero_grimstroke" },
        gyrocopter_call_down = { mode = "always", raw = 2, kind = "hero", label = "Call Down", hero = "npc_dota_hero_gyrocopter" },
        gyrocopter_homing_missile = { mode = "always", raw = 2, kind = "hero", label = "Homing Missile", hero = "npc_dota_hero_gyrocopter" },
        harpy_storm_chain_lightning = { mode = "off", raw = 0, kind = "other", label = "Chain Lightning", unit = "npc_dota_neutral_harpy_storm" },
        hoodwink_acorn_shot = { mode = "off", raw = 0, kind = "hero", label = "Acorn Shot", hero = "npc_dota_hero_hoodwink" },
        hoodwink_bushwhack = { mode = "always", raw = 2, kind = "hero", label = "Bushwhack", hero = "npc_dota_hero_hoodwink" },
        hoodwink_hunters_boomerang = { mode = "always", raw = 2, kind = "hero", label = "Hunter's Boomerang", hero = "npc_dota_hero_hoodwink" },
        hoodwink_sharpshooter = { mode = "always", raw = 2, kind = "hero", label = "Sharpshooter", hero = "npc_dota_hero_hoodwink" },
        huskar_inner_fire = { mode = "always", raw = 2, kind = "hero", label = "Inner Fire", hero = "npc_dota_hero_huskar" },
        huskar_life_break = { mode = "always", raw = 2, kind = "hero", label = "Life Break", hero = "npc_dota_hero_huskar" },
        ice_shaman_incendiary_bomb = { mode = "off", raw = 0, kind = "other", label = "Icefire Bomb", unit = "npc_dota_neutral_ice_shaman" },
        invoker_cold_snap = { mode = "off", raw = 0, kind = "hero", label = "Cold Snap", hero = "npc_dota_hero_invoker" },
        invoker_deafening_blast = { mode = "always", raw = 2, kind = "hero", label = "Deafening Blast", hero = "npc_dota_hero_invoker" },
        invoker_emp = { mode = "always", raw = 2, kind = "hero", label = "E.M.P.", hero = "npc_dota_hero_invoker" },
        invoker_sun_strike = { mode = "always", raw = 2, kind = "hero", label = "Sun Strike", hero = "npc_dota_hero_invoker" },
        invoker_tornado = { mode = "always", raw = 2, kind = "hero", label = "Tornado", hero = "npc_dota_hero_invoker" },
        item_abyssal_blade = { mode = "always", raw = 2, kind = "item", label = "Abyssal Blade" },
        item_blink = { mode = "always", raw = 2, kind = "item", label = "Blink Dagger" },
        item_blood_grenade = { mode = "off", raw = 0, kind = "item", label = "Blood Grenade" },
        item_bloodslinger = { mode = "off", raw = 0, kind = "item", label = "Bloodslinger" },
        item_brick = { mode = "off", raw = 0, kind = "item", label = "Brick" },
        item_cyclone = { mode = "always", raw = 2, kind = "item", label = "Eul's Scepter of Divinity" },
        item_dagon = { mode = "always", raw = 2, kind = "item", label = "Dagon" },
        item_devastator = { mode = "off", raw = 0, kind = "item", label = "Parasma" },
        item_essence_distiller = { mode = "off", raw = 0, kind = "item", label = "Essence Distiller" },
        item_ethereal_blade = { mode = "always", raw = 2, kind = "item", label = "Ethereal Blade" },
        item_fallen_sky = { mode = "always", raw = 2, kind = "item", label = "Fallen Sky" },
        item_gungir = { mode = "always", raw = 2, kind = "item", label = "Gleipnir" },
        item_harpoon = { mode = "always", raw = 2, kind = "item", label = "Harpoon" },
        item_heavens_halberd = { mode = "always", raw = 2, kind = "item", label = "Heaven's Halberd" },
        item_meteor_hammer = { mode = "always", raw = 2, kind = "item", label = "Meteor Hammer" },
        item_mind_breaker = { mode = "always", raw = 2, kind = "item", label = "Mind Breaker" },
        item_nullifier = { mode = "always", raw = 2, kind = "item", label = "Nullifier" },
        item_orchid = { mode = "off", raw = 0, kind = "item", label = "Orchid Malevolence" },
        item_rod_of_atos = { mode = "always", raw = 2, kind = "item", label = "Rod of Atos" },
        item_sheepstick = { mode = "always", raw = 2, kind = "item", label = "Scythe of Vyse" },
        item_silver_edge = { mode = "off", raw = 0, kind = "item", label = "Silver Edge" },
        item_starforge = { mode = "always", raw = 2, kind = "item", label = "Starforge" },
        item_urn_of_shadows = { mode = "off", raw = 0, kind = "item", label = "Urn of Shadows" },
        item_witch_blade = { mode = "off", raw = 0, kind = "item", label = "Witch Blade" },
        jakiro_ice_path = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Ice Path",
            hero = "npc_dota_hero_jakiro",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        juggernaut_omni_slash = { mode = "always", raw = 2, kind = "hero", label = "Omnislash", hero = "npc_dota_hero_juggernaut" },
        keeper_of_the_light_blinding_light = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Blinding Light",
            hero = "npc_dota_hero_keeper_of_the_light",
        },
        keeper_of_the_light_illuminate = { mode = "off", raw = 0, kind = "hero", label = "Illuminate", hero = "npc_dota_hero_keeper_of_the_light" },
        keeper_of_the_light_radiant_bind = { mode = "always", raw = 2, kind = "hero", label = "Solar Bind", hero = "npc_dota_hero_keeper_of_the_light" },
        kez_grappling_claw = { mode = "always", raw = 2, kind = "hero", label = "Grappling Claw", hero = "npc_dota_hero_kez" },
        kez_kazurai_katana = { mode = "always", raw = 2, kind = "hero", label = "Kazurai Katana", hero = "npc_dota_hero_kez" },
        kez_talon_toss = { mode = "always", raw = 2, kind = "hero", label = "Talon Toss", hero = "npc_dota_hero_kez" },
        kobold_disarm = { mode = "off", raw = 0, kind = "other", label = "Steal Weapon", unit = "npc_dota_neutral_kobold_tunneler" },
        kunkka_ghostship = { mode = "always", raw = 2, kind = "hero", label = "Ghostship", hero = "npc_dota_hero_kunkka" },
        kunkka_torrent = { mode = "always", raw = 2, kind = "hero", label = "Torrent", hero = "npc_dota_hero_kunkka" },
        kunkka_x_marks_the_spot = { mode = "always", raw = 2, kind = "hero", label = "X Marks the Spot", hero = "npc_dota_hero_kunkka" },
        largo_catchy_lick = { mode = "always", raw = 2, kind = "hero", label = "Catchy Lick", hero = "npc_dota_hero_largo" },
        largo_frogstomp = { mode = "off", raw = 0, kind = "hero", label = "Frogstomp", hero = "npc_dota_hero_largo" },
        legion_commander_duel = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Duel",
            hero = "npc_dota_hero_legion_commander",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        legion_commander_overwhelming_odds = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Overwhelming Odds",
            hero = "npc_dota_hero_legion_commander",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        leshrac_lightning_storm = { mode = "always", raw = 2, kind = "hero", label = "Lightning Storm", hero = "npc_dota_hero_leshrac" },
        leshrac_split_earth = { mode = "always", raw = 2, kind = "hero", label = "Split Earth", hero = "npc_dota_hero_leshrac" },
        lich_chain_frost = { mode = "always", raw = 2, kind = "hero", label = "Chain Frost", hero = "npc_dota_hero_lich" },
        lich_frost_nova = { mode = "always", raw = 2, kind = "hero", label = "Frost Blast", hero = "npc_dota_hero_lich" },
        lich_sinister_gaze = { mode = "always", raw = 2, kind = "hero", label = "Sinister Gaze", hero = "npc_dota_hero_lich" },
        life_stealer_infest = { mode = "always", raw = 2, kind = "hero", label = "Infest", hero = "npc_dota_hero_life_stealer" },
        life_stealer_open_wounds = { mode = "always", raw = 2, kind = "hero", label = "Open Wounds", hero = "npc_dota_hero_life_stealer" },
        lina_dragon_slave = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Dragon Slave",
            hero = "npc_dota_hero_lina",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        lina_laguna_blade = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Laguna Blade",
            hero = "npc_dota_hero_lina",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        lina_light_strike_array = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Light Strike Array",
            hero = "npc_dota_hero_lina",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        lion_finger_of_death = { mode = "always", raw = 2, kind = "hero", label = "Finger of Death", hero = "npc_dota_hero_lion" },
        lion_impale = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Earth Spike",
            hero = "npc_dota_hero_lion",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        lion_mana_drain = { mode = "off", raw = 0, kind = "hero", label = "Mana Drain", hero = "npc_dota_hero_lion" },
        lion_voodoo = { mode = "always", raw = 2, kind = "hero", label = "Hex", hero = "npc_dota_hero_lion" },
        lone_druid_savage_roar = { mode = "always", raw = 2, kind = "hero", label = "Savage Roar", hero = "npc_dota_hero_lone_druid" },
        luna_lucent_beam = { mode = "always", raw = 2, kind = "hero", label = "Lucent Beam", hero = "npc_dota_hero_luna" },
        lycan_summon_wolves_hamstring = {
            mode = "off",
            raw = 0,
            kind = "hero",
            label = "Hamstring",
            hero = "npc_dota_hero_lycan",
            unit = "npc_dota_lycan_wolf5",
        },
        magnataur_horn_toss = { mode = "always", raw = 2, kind = "hero", label = "Horn Toss", hero = "npc_dota_hero_magnataur" },
        magnataur_reverse_polarity = { mode = "always", raw = 2, kind = "hero", label = "Reverse Polarity", hero = "npc_dota_hero_magnataur" },
        magnataur_shockwave = { mode = "always", raw = 2, kind = "hero", label = "Shockwave", hero = "npc_dota_hero_magnataur" },
        magnataur_skewer = { mode = "always", raw = 2, kind = "hero", label = "Skewer", hero = "npc_dota_hero_magnataur" },
        marci_companion_run = { mode = "always", raw = 2, kind = "hero", label = "Rebound", hero = "npc_dota_hero_marci" },
        marci_grapple = { mode = "always", raw = 2, kind = "hero", label = "Dispose", hero = "npc_dota_hero_marci" },
        mars_gods_rebuke = { mode = "always", raw = 2, kind = "hero", label = "God's Rebuke", hero = "npc_dota_hero_mars" },
        mars_spear = { mode = "always", raw = 2, kind = "hero", label = "Spear of Mars", hero = "npc_dota_hero_mars" },
        medusa_mystic_snake = { mode = "always", raw = 2, kind = "hero", label = "Mystic Snake", hero = "npc_dota_hero_medusa" },
        meepo_earthbind = { mode = "always", raw = 2, kind = "hero", label = "Earthbind", hero = "npc_dota_hero_meepo" },
        meepo_fling_release = { mode = "off", raw = 0, kind = "hero", label = "Fling", hero = "npc_dota_hero_meepo" },
        meepo_poof = { mode = "always", raw = 2, kind = "hero", label = "Poof", hero = "npc_dota_hero_meepo" },
        mirana_arrow = { mode = "always", raw = 2, kind = "hero", label = "Sacred Arrow", hero = "npc_dota_hero_mirana" },
        mirana_starfall = { mode = "always", raw = 2, kind = "hero", label = "Starstorm", hero = "npc_dota_hero_mirana" },
        monkey_king_boundless_strike = { mode = "always", raw = 2, kind = "hero", label = "Boundless Strike", hero = "npc_dota_hero_monkey_king" },
        monkey_king_primal_spring = { mode = "always", raw = 2, kind = "hero", label = "Primal Spring", hero = "npc_dota_hero_monkey_king" },
        morphling_adaptive_strike_agi = { mode = "always", raw = 2, kind = "hero", label = "Adaptive Strike", hero = "npc_dota_hero_morphling" },
        morphling_adaptive_strike_str = { mode = "always", raw = 2, kind = "hero", label = "Adaptive Strike", hero = "npc_dota_hero_morphling" },
        morphling_replicate = { mode = "always", raw = 2, kind = "hero", label = "Morph", hero = "npc_dota_hero_morphling" },
        morphling_waveform = { mode = "always", raw = 2, kind = "hero", label = "Waveform", hero = "npc_dota_hero_morphling" },
        mud_golem_hurl_big_boulder = { mode = "off", raw = 0, kind = "other", label = "Hurl Big Boulder", unit = "npc_dota_neutral_mud_golem" },
        mud_golem_hurl_boulder = { mode = "off", raw = 0, kind = "other", label = "Hurl Boulder", unit = "npc_dota_neutral_mud_golem_split" },
        muerta_dead_shot = { mode = "always", raw = 2, kind = "hero", label = "Dead Shot", hero = "npc_dota_hero_muerta" },
        muerta_spectral_slug = { mode = "always", raw = 2, kind = "hero", label = "Spectral Slug", hero = "npc_dota_hero_muerta" },
        naga_siren_ensnare = { mode = "always", raw = 2, kind = "hero", label = "Ensnare", hero = "npc_dota_hero_naga_siren" },
        naga_siren_song_of_the_siren = { mode = "always", raw = 2, kind = "hero", label = "Song of the Siren", hero = "npc_dota_hero_naga_siren" },
        necrolyte_death_pulse = { mode = "off", raw = 0, kind = "hero", label = "Death Pulse", hero = "npc_dota_hero_necrolyte" },
        necrolyte_reapers_scythe = { mode = "always", raw = 2, kind = "hero", label = "Reaper's Scythe", hero = "npc_dota_hero_necrolyte" },
        nevermore_requiem = { mode = "always", raw = 2, kind = "hero", label = "Requiem of Souls", hero = "npc_dota_hero_nevermore" },
        nevermore_shadowraze1 = { mode = "always", raw = 2, kind = "hero", label = "Shadowraze", hero = "npc_dota_hero_nevermore" },
        nevermore_shadowraze2 = { mode = "always", raw = 2, kind = "hero", label = "Shadowraze", hero = "npc_dota_hero_nevermore" },
        nevermore_shadowraze3 = { mode = "always", raw = 2, kind = "hero", label = "Shadowraze", hero = "npc_dota_hero_nevermore" },
        night_stalker_void = { mode = "always", raw = 2, kind = "hero", label = "Void", hero = "npc_dota_hero_night_stalker" },
        nyx_assassin_impale = { mode = "always", raw = 2, kind = "hero", label = "Impale", hero = "npc_dota_hero_nyx_assassin" },
        nyx_assassin_jolt = { mode = "always", raw = 2, kind = "hero", label = "Mind Flare", hero = "npc_dota_hero_nyx_assassin" },
        nyx_assassin_vendetta = { mode = "off", raw = 0, kind = "hero", label = "Vendetta", hero = "npc_dota_hero_nyx_assassin" },
        obsidian_destroyer_arcane_orb = { mode = "off", raw = 0, kind = "hero", label = "Arcane Orb", hero = "npc_dota_hero_obsidian_destroyer" },
        obsidian_destroyer_astral_imprisonment = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Astral Imprisonment",
            hero = "npc_dota_hero_obsidian_destroyer",
        },
        obsidian_destroyer_sanity_eclipse = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Sanity's Eclipse",
            hero = "npc_dota_hero_obsidian_destroyer",
        },
        ogre_bruiser_ogre_smash = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Ogre Smash!",
            unit = "npc_dota_neutral_ogre_mauler",
            in_dodge_spells = true,
        },
        ogre_magi_fireblast = { mode = "always", raw = 2, kind = "hero", label = "Fireblast", hero = "npc_dota_hero_ogre_magi" },
        ogre_magi_ignite = { mode = "off", raw = 0, kind = "hero", label = "Ignite", hero = "npc_dota_hero_ogre_magi" },
        ogre_magi_unrefined_fireblast = { mode = "always", raw = 2, kind = "hero", label = "Unrefined Fireblast", hero = "npc_dota_hero_ogre_magi" },
        ogre_seal_flop = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Seal Flop",
            unit = "npc_dota_neutral_ogre_seal",
            in_dodge_spells = true,
        },
        omniknight_hammer_of_purity = { mode = "off", raw = 0, kind = "hero", label = "Hammer of Purity", hero = "npc_dota_hero_omniknight" },
        oracle_false_promise = { mode = "always", raw = 2, kind = "hero", label = "False Promise", hero = "npc_dota_hero_oracle" },
        oracle_fates_edict = { mode = "off", raw = 0, kind = "hero", label = "Fate's Edict", hero = "npc_dota_hero_oracle" },
        oracle_fortunes_end = { mode = "always", raw = 2, kind = "hero", label = "Fortune's End", hero = "npc_dota_hero_oracle" },
        oracle_purifying_flames = { mode = "off", raw = 0, kind = "hero", label = "Purifying Flames", hero = "npc_dota_hero_oracle" },
        pangolier_gyroshell = { mode = "always", raw = 2, kind = "hero", label = "Rolling Thunder", hero = "npc_dota_hero_pangolier" },
        pangolier_shield_crash = { mode = "always", raw = 2, kind = "hero", label = "Shield Crash", hero = "npc_dota_hero_pangolier" },
        pangolier_swashbuckle = { mode = "always", raw = 2, kind = "hero", label = "Swashbuckle", hero = "npc_dota_hero_pangolier" },
        phantom_assassin_fan_of_knives = { mode = "always", raw = 2, kind = "hero", label = "Fan of Knives", hero = "npc_dota_hero_phantom_assassin" },
        phantom_assassin_phantom_strike = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Phantom Strike",
            hero = "npc_dota_hero_phantom_assassin",
        },
        phantom_assassin_stifling_dagger = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Stifling Dagger",
            hero = "npc_dota_hero_phantom_assassin",
        },
        phantom_lancer_spirit_lance = { mode = "always", raw = 2, kind = "hero", label = "Spirit Lance", hero = "npc_dota_hero_phantom_lancer" },
        phoenix_fire_spirits = { mode = "off", raw = 0, kind = "hero", label = "Fire Spirits", hero = "npc_dota_hero_phoenix" },
        phoenix_icarus_dive = { mode = "always", raw = 2, kind = "hero", label = "Icarus Dive", hero = "npc_dota_hero_phoenix" },
        phoenix_supernova = { mode = "always", raw = 2, kind = "hero", label = "Supernova", hero = "npc_dota_hero_phoenix" },
        polar_furbolg_ursa_warrior_thunder_clap = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Thunder Clap",
            unit = "npc_dota_neutral_polar_furbolg_ursa_warrior",
        },
        primal_beast_onslaught = { mode = "always", raw = 2, kind = "hero", label = "Onslaught", hero = "npc_dota_hero_primal_beast" },
        primal_beast_pulverize = { mode = "always", raw = 2, kind = "hero", label = "Pulverize", hero = "npc_dota_hero_primal_beast" },
        primal_beast_rock_throw = { mode = "always", raw = 2, kind = "hero", label = "Rock Throw", hero = "npc_dota_hero_primal_beast" },
        puck_dream_coil = { mode = "always", raw = 2, kind = "hero", label = "Dream Coil", hero = "npc_dota_hero_puck" },
        puck_illusory_orb = { mode = "always", raw = 2, kind = "hero", label = "Illusory Orb", hero = "npc_dota_hero_puck" },
        puck_waning_rift = { mode = "always", raw = 2, kind = "hero", label = "Waning Rift", hero = "npc_dota_hero_puck" },
        pudge_dismember = { mode = "always", raw = 2, kind = "hero", label = "Dismember", hero = "npc_dota_hero_pudge" },
        pudge_meat_hook = { mode = "always", raw = 2, kind = "hero", label = "Meat Hook", hero = "npc_dota_hero_pudge" },
        pugna_decrepify = { mode = "always", raw = 2, kind = "hero", label = "Decrepify", hero = "npc_dota_hero_pugna" },
        pugna_life_drain = { mode = "always", raw = 2, kind = "hero", label = "Life Drain", hero = "npc_dota_hero_pugna" },
        queenofpain_blink = { mode = "off", raw = 0, kind = "hero", label = "Blink", hero = "npc_dota_hero_queenofpain" },
        queenofpain_scream_of_pain = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Scream Of Pain",
            hero = "npc_dota_hero_queenofpain",
            in_dodge_stats = true,
        },
        queenofpain_shadow_strike = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Shadow Strike",
            hero = "npc_dota_hero_queenofpain",
            in_dodge_stats = true,
        },
        queenofpain_sonic_wave = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Sonic Wave",
            hero = "npc_dota_hero_queenofpain",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        radigull_eggstremism = {
            mode = "off",
            raw = 0,
            kind = "other",
            label = "Eggstremism",
            unit = "npc_dota_neutral_radigull",
            in_dodge_spells = true,
        },
        rattletrap_hookshot = { mode = "always", raw = 2, kind = "hero", label = "Hookshot", hero = "npc_dota_hero_rattletrap" },
        rattletrap_rocket_flare = { mode = "off", raw = 0, kind = "hero", label = "Rocket Flare", hero = "npc_dota_hero_rattletrap" },
        razor_static_link = { mode = "always", raw = 2, kind = "hero", label = "Static Link", hero = "npc_dota_hero_razor" },
        riki_blink_strike = { mode = "always", raw = 2, kind = "hero", label = "Blink Strike", hero = "npc_dota_hero_riki" },
        riki_smoke_screen = { mode = "always", raw = 2, kind = "hero", label = "Smoke Screen", hero = "npc_dota_hero_riki" },
        riki_tricks_of_the_trade = { mode = "always", raw = 2, kind = "hero", label = "Tricks of the Trade", hero = "npc_dota_hero_riki" },
        ringmaster_impalement = { mode = "always", raw = 2, kind = "hero", label = "Impalement Arts", hero = "npc_dota_hero_ringmaster" },
        ringmaster_summon_unicycle = { mode = "always", raw = 2, kind = "hero", label = "Unicycle", hero = "npc_dota_hero_ringmaster" },
        ringmaster_tame_the_beasts = { mode = "always", raw = 2, kind = "hero", label = "Tame the Beasts", hero = "npc_dota_hero_ringmaster" },
        ringmaster_wheel = { mode = "always", raw = 2, kind = "hero", label = "Wheel of Wonder", hero = "npc_dota_hero_ringmaster" },
        roshan_slam = { mode = "off", raw = 0, kind = "other", label = "Slam", unit = "npc_dota_roshan" },
        rubick_fade_bolt = { mode = "always", raw = 2, kind = "hero", label = "Fade Bolt", hero = "npc_dota_hero_rubick" },
        rubick_spell_steal = { mode = "off", raw = 0, kind = "hero", label = "Spell Steal", hero = "npc_dota_hero_rubick" },
        rubick_telekinesis = { mode = "always", raw = 2, kind = "hero", label = "Telekinesis", hero = "npc_dota_hero_rubick" },
        sandking_burrowstrike = { mode = "off", raw = 0, kind = "hero", label = "Burrowstrike", hero = "npc_dota_hero_sand_king" },
        sandking_epicenter = { mode = "always", raw = 2, kind = "hero", label = "Epicenter", hero = "npc_dota_hero_sand_king" },
        sandking_scorpion_strike = { mode = "always", raw = 2, kind = "hero", label = "Stinger", hero = "npc_dota_hero_sand_king" },
        satyr_hellcaller_shockwave = { mode = "off", raw = 0, kind = "other", label = "Shockwave", unit = "npc_dota_neutral_satyr_hellcaller" },
        satyr_soulstealer_mana_burn = { mode = "off", raw = 0, kind = "other", label = "Mana Burn", unit = "npc_dota_neutral_satyr_soulstealer" },
        satyr_trickster_purge = { mode = "off", raw = 0, kind = "other", label = "Purge", unit = "npc_dota_neutral_satyr_trickster" },
        shadow_demon_demonic_purge = { mode = "always", raw = 2, kind = "hero", label = "Demonic Purge", hero = "npc_dota_hero_shadow_demon" },
        shadow_demon_disruption = { mode = "always", raw = 2, kind = "hero", label = "Disruption", hero = "npc_dota_hero_shadow_demon" },
        shadow_demon_disseminate = { mode = "always", raw = 2, kind = "hero", label = "Disseminate", hero = "npc_dota_hero_shadow_demon" },
        shadow_demon_shadow_poison = { mode = "off", raw = 0, kind = "hero", label = "Shadow Poison", hero = "npc_dota_hero_shadow_demon" },
        shadow_demon_shadow_poison_release = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Shadow Poison Release",
            hero = "npc_dota_hero_shadow_demon",
        },
        shadow_shaman_ether_shock = { mode = "always", raw = 2, kind = "hero", label = "Ether Shock", hero = "npc_dota_hero_shadow_shaman" },
        shadow_shaman_shackles = { mode = "always", raw = 2, kind = "hero", label = "Shackles", hero = "npc_dota_hero_shadow_shaman" },
        shadow_shaman_voodoo = { mode = "always", raw = 2, kind = "hero", label = "Hex", hero = "npc_dota_hero_shadow_shaman" },
        silencer_curse_of_the_silent = { mode = "off", raw = 0, kind = "hero", label = "Arcane Curse", hero = "npc_dota_hero_silencer" },
        silencer_global_silence = { mode = "off", raw = 0, kind = "hero", label = "Global Silence", hero = "npc_dota_hero_silencer" },
        silencer_last_word = { mode = "always", raw = 2, kind = "hero", label = "Last Word", hero = "npc_dota_hero_silencer" },
        skeleton_king_hellfire_blast = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Wraithfire Blast",
            hero = "npc_dota_hero_skeleton_king",
            in_dodge_stats = true,
        },
        skywrath_mage_ancient_seal = { mode = "always", raw = 2, kind = "hero", label = "Ancient Seal", hero = "npc_dota_hero_skywrath_mage" },
        skywrath_mage_arcane_bolt = { mode = "always", raw = 2, kind = "hero", label = "Arcane Bolt", hero = "npc_dota_hero_skywrath_mage" },
        skywrath_mage_concussive_shot = { mode = "always", raw = 2, kind = "hero", label = "Concussive Shot", hero = "npc_dota_hero_skywrath_mage" },
        slardar_amplify_damage = { mode = "off", raw = 0, kind = "hero", label = "Corrosive Haze", hero = "npc_dota_hero_slardar" },
        slardar_bash = { mode = "always", raw = 2, kind = "hero", label = "Bash of the Deep", hero = "npc_dota_hero_slardar" },
        slardar_slithereen_crush = { mode = "always", raw = 2, kind = "hero", label = "Slithereen Crush", hero = "npc_dota_hero_slardar" },
        slark_pounce = { mode = "always", raw = 2, kind = "hero", label = "Pounce", hero = "npc_dota_hero_slark" },
        snapfire_firesnap_cookie = { mode = "always", raw = 2, kind = "hero", label = "Firesnap Cookie", hero = "npc_dota_hero_snapfire" },
        snapfire_scatterblast = { mode = "always", raw = 2, kind = "hero", label = "Scatterblast", hero = "npc_dota_hero_snapfire" },
        sniper_assassinate = { mode = "always", raw = 2, kind = "hero", label = "Assassinate", hero = "npc_dota_hero_sniper" },
        sniper_concussive_grenade = { mode = "always", raw = 2, kind = "hero", label = "Concussive Grenade", hero = "npc_dota_hero_sniper" },
        spawnlord_master_freeze = { mode = "off", raw = 0, kind = "other", label = "Petrify", unit = "npc_dota_neutral_prowler_shaman" },
        spawnlord_master_stomp = { mode = "off", raw = 0, kind = "other", label = "Desecrate", unit = "npc_dota_neutral_prowler_shaman" },
        spectre_spectral_dagger = { mode = "always", raw = 2, kind = "hero", label = "Spectral Dagger", hero = "npc_dota_hero_spectre" },
        spirit_breaker_charge_of_darkness = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Charge of Darkness",
            hero = "npc_dota_hero_spirit_breaker",
        },
        spirit_breaker_nether_strike = { mode = "always", raw = 2, kind = "hero", label = "Nether Strike", hero = "npc_dota_hero_spirit_breaker" },
        storm_spirit_ball_lightning = { mode = "always", raw = 2, kind = "hero", label = "Ball Lightning", hero = "npc_dota_hero_storm_spirit" },
        storm_spirit_electric_vortex = { mode = "always", raw = 2, kind = "hero", label = "Electric Vortex", hero = "npc_dota_hero_storm_spirit" },
        sven_storm_bolt = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Storm Hammer",
            hero = "npc_dota_hero_sven",
            in_dodge_stats = true,
        },
        techies_mutually_assured_destruction = { mode = "always", raw = 2, kind = "hero", label = "M.A.D.", hero = "npc_dota_hero_techies" },
        techies_reactive_tazer = { mode = "off", raw = 0, kind = "hero", label = "Reactive Tazer", hero = "npc_dota_hero_techies" },
        techies_sticky_bomb = { mode = "always", raw = 2, kind = "hero", label = "Sticky Bomb", hero = "npc_dota_hero_techies" },
        techies_suicide = { mode = "always", raw = 2, kind = "hero", label = "Blast Off!", hero = "npc_dota_hero_techies" },
        templar_assassin_meld = { mode = "always", raw = 2, kind = "hero", label = "Meld", hero = "npc_dota_hero_templar_assassin" },
        terrorblade_reflection = { mode = "always", raw = 2, kind = "hero", label = "Reflection", hero = "npc_dota_hero_terrorblade" },
        terrorblade_sunder = { mode = "always", raw = 2, kind = "hero", label = "Sunder", hero = "npc_dota_hero_terrorblade" },
        tidehunter_anchor_smash = { mode = "always", raw = 2, kind = "hero", label = "Anchor Smash", hero = "npc_dota_hero_tidehunter" },
        tidehunter_dead_in_the_water = { mode = "always", raw = 2, kind = "hero", label = "Dead in the Water", hero = "npc_dota_hero_tidehunter" },
        tidehunter_gush = { mode = "always", raw = 2, kind = "hero", label = "Gush", hero = "npc_dota_hero_tidehunter" },
        tidehunter_ravage = { mode = "always", raw = 2, kind = "hero", label = "Ravage", hero = "npc_dota_hero_tidehunter" },
        tinker_laser = { mode = "always", raw = 2, kind = "hero", label = "Laser", hero = "npc_dota_hero_tinker" },
        tinker_warp_grenade = { mode = "always", raw = 2, kind = "hero", label = "Warp Flare", hero = "npc_dota_hero_tinker" },
        tiny_avalanche = { mode = "always", raw = 2, kind = "hero", label = "Avalanche", hero = "npc_dota_hero_tiny" },
        tiny_toss = { mode = "always", raw = 2, kind = "hero", label = "Toss", hero = "npc_dota_hero_tiny" },
        tiny_toss_tree = { mode = "always", raw = 2, kind = "hero", label = "Tree Throw", hero = "npc_dota_hero_tiny" },
        treant_leech_seed = { mode = "off", raw = 0, kind = "hero", label = "Leech Seed", hero = "npc_dota_hero_treant" },
        treant_overgrowth = { mode = "always", raw = 2, kind = "hero", label = "Overgrowth", hero = "npc_dota_hero_treant" },
        troll_warlord_battle_trance = { mode = "off", raw = 0, kind = "hero", label = "Battle Trance", hero = "npc_dota_hero_troll_warlord" },
        troll_warlord_berserkers_rage = { mode = "always", raw = 2, kind = "hero", label = "Berserker's Rage", hero = "npc_dota_hero_troll_warlord" },
        troll_warlord_whirling_axes_melee = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Whirling Axes (Melee)",
            hero = "npc_dota_hero_troll_warlord",
        },
        troll_warlord_whirling_axes_ranged = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Whirling Axes (Ranged)",
            hero = "npc_dota_hero_troll_warlord",
        },
        tusk_snowball = { mode = "always", raw = 2, kind = "hero", label = "Snowball", hero = "npc_dota_hero_tusk" },
        tusk_walrus_kick = { mode = "always", raw = 2, kind = "hero", label = "Walrus Kick", hero = "npc_dota_hero_tusk" },
        tusk_walrus_punch = { mode = "always", raw = 2, kind = "hero", label = "Walrus PUNCH!", hero = "npc_dota_hero_tusk" },
        undying_bite = { mode = "off", raw = 0, kind = "hero", label = "Zombie Bite", hero = "npc_dota_hero_undying" },
        undying_decay = { mode = "off", raw = 0, kind = "hero", label = "Decay", hero = "npc_dota_hero_undying" },
        undying_soul_rip = { mode = "always", raw = 2, kind = "hero", label = "Soul Rip", hero = "npc_dota_hero_undying" },
        undying_tombstone = { mode = "always", raw = 2, kind = "hero", label = "Tombstone", hero = "npc_dota_hero_undying" },
        ursa_earthshock = { mode = "off", raw = 0, kind = "hero", label = "Earthshock", hero = "npc_dota_hero_ursa" },
        vengefulspirit_magic_missile = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Magic Missile",
            hero = "npc_dota_hero_vengefulspirit",
            in_dodge_stats = true,
        },
        vengefulspirit_nether_swap = { mode = "always", raw = 2, kind = "hero", label = "Nether Swap", hero = "npc_dota_hero_vengefulspirit" },
        venomancer_noxious_plague = { mode = "always", raw = 2, kind = "hero", label = "Noxious Plague", hero = "npc_dota_hero_venomancer" },
        venomancer_venomous_gale = { mode = "always", raw = 2, kind = "hero", label = "Venomous Gale", hero = "npc_dota_hero_venomancer" },
        viper_nose_dive = { mode = "always", raw = 2, kind = "hero", label = "Nosedive", hero = "npc_dota_hero_viper" },
        viper_viper_strike = { mode = "always", raw = 2, kind = "hero", label = "Viper Strike", hero = "npc_dota_hero_viper" },
        visage_grave_chill = { mode = "off", raw = 0, kind = "hero", label = "Grave Chill", hero = "npc_dota_hero_visage" },
        visage_soul_assumption = { mode = "always", raw = 2, kind = "hero", label = "Soul Assumption", hero = "npc_dota_hero_visage" },
        visage_summon_familiars_stone_form = { mode = "always", raw = 2, kind = "hero", label = "Stone Form", hero = "npc_dota_hero_visage" },
        void_spirit_aether_remnant = { mode = "always", raw = 2, kind = "hero", label = "Aether Remnant", hero = "npc_dota_hero_void_spirit" },
        void_spirit_astral_step = {
            mode = "always",
            raw = 2,
            kind = "hero",
            label = "Astral Step",
            hero = "npc_dota_hero_void_spirit",
            in_dodge_stats = true,
        },
        void_spirit_dissimilate = { mode = "always", raw = 2, kind = "hero", label = "Dissimilate", hero = "npc_dota_hero_void_spirit" },
        void_spirit_resonant_pulse = { mode = "always", raw = 2, kind = "hero", label = "Resonant Pulse", hero = "npc_dota_hero_void_spirit" },
        warlock_fatal_bonds = { mode = "off", raw = 0, kind = "hero", label = "Fatal Bonds", hero = "npc_dota_hero_warlock" },
        warlock_rain_of_chaos = { mode = "always", raw = 2, kind = "hero", label = "Chaotic Offering", hero = "npc_dota_hero_warlock" },
        warlock_shadow_word = { mode = "off", raw = 0, kind = "hero", label = "Shadow Word", hero = "npc_dota_hero_warlock" },
        warpine_raider_seed_shot = { mode = "off", raw = 0, kind = "other", label = "Snowball Shot", unit = "npc_dota_neutral_warpine_raider" },
        weaver_the_swarm = { mode = "off", raw = 0, kind = "hero", label = "The Swarm", hero = "npc_dota_hero_weaver" },
        weaver_time_lapse = { mode = "always", raw = 2, kind = "hero", label = "Time Lapse", hero = "npc_dota_hero_weaver" },
        windrunner_powershot = { mode = "always", raw = 2, kind = "hero", label = "Powershot", hero = "npc_dota_hero_windrunner" },
        windrunner_shackleshot = { mode = "always", raw = 2, kind = "hero", label = "Shackleshot", hero = "npc_dota_hero_windrunner" },
        winter_wyvern_splinter_blast = { mode = "off", raw = 0, kind = "hero", label = "Splinter Blast", hero = "npc_dota_hero_winter_wyvern" },
        winter_wyvern_winters_curse = { mode = "always", raw = 2, kind = "hero", label = "Winter's Curse", hero = "npc_dota_hero_winter_wyvern" },
        witch_doctor_death_ward = { mode = "always", raw = 2, kind = "hero", label = "Death Ward", hero = "npc_dota_hero_witch_doctor" },
        witch_doctor_maledict = { mode = "always", raw = 2, kind = "hero", label = "Maledict", hero = "npc_dota_hero_witch_doctor" },
        witch_doctor_paralyzing_cask = { mode = "always", raw = 2, kind = "hero", label = "Paralyzing Cask", hero = "npc_dota_hero_witch_doctor" },
        zuus_arc_lightning = { mode = "off", raw = 0, kind = "hero", label = "Arc Lightning", hero = "npc_dota_hero_zuus" },
        zuus_heavenly_jump = { mode = "off", raw = 0, kind = "hero", label = "Heavenly Jump", hero = "npc_dota_hero_zuus" },
        zuus_lightning_bolt = { mode = "off", raw = 0, kind = "hero", label = "Lightning Bolt", hero = "npc_dota_hero_zuus" },
        zuus_thundergods_wrath = { mode = "off", raw = 0, kind = "hero", label = "Thundergod's Wrath", hero = "npc_dota_hero_zuus" },
    },
    dodges = {
        abaddon_aphotic_shield = { mode = "always", raw = 2, kind = "ability", label = "Aphotic Shield", hero = "npc_dota_hero_abaddon" },
        abaddon_borrowed_time = { mode = "off", raw = 0, kind = "ability", label = "Borrowed Time", hero = "npc_dota_hero_abaddon" },
        alchemist_berserk_potion = { mode = "always", raw = 2, kind = "ability", label = "Berserk Potion", hero = "npc_dota_hero_alchemist" },
        alchemist_chemical_rage = { mode = "always", raw = 2, kind = "ability", label = "Chemical Rage", hero = "npc_dota_hero_alchemist" },
        antimage_blink = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Blink",
            hero = "npc_dota_hero_antimage",
            priority = 34,
        },
        antimage_counterspell = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Counterspell",
            hero = "npc_dota_hero_antimage",
            priority = 35,
        },
        bane_nightmare = { mode = "always", raw = 2, kind = "ability", label = "Nightmare", hero = "npc_dota_hero_bane" },
        ["bane_nightmare@enemy"] = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "Nightmare",
            hero = "npc_dota_hero_bane",
            variant = "enemy",
        },
        bounty_hunter_wind_walk = { mode = "always", raw = 2, kind = "ability", label = "Shadow Walk", hero = "npc_dota_hero_bounty_hunter" },
        bounty_hunter_wind_walk_ally = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Friendly Shadow",
            hero = "npc_dota_hero_bounty_hunter",
        },
        brewmaster_drunken_brawler = { mode = "always", raw = 2, kind = "ability", label = "Drunken Brawler", hero = "npc_dota_hero_brewmaster" },
        brewmaster_liquid_courage = { mode = "always", raw = 2, kind = "ability", label = "Liquid Courage", hero = "npc_dota_hero_brewmaster" },
        broodmother_insatiable_hunger = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Insatiable Hunger",
            hero = "npc_dota_hero_broodmother",
        },
        by_move = { mode = "always", raw = 2, kind = "move", priority = 2 },
        chaos_knight_phantasm = { mode = "off", raw = 0, kind = "ability", label = "Phantasm", hero = "npc_dota_hero_chaos_knight" },
        clinkz_strafe = { mode = "always", raw = 2, kind = "ability", label = "Strafe", hero = "npc_dota_hero_clinkz" },
        clinkz_wind_walk = { mode = "always", raw = 2, kind = "ability", label = "Skeleton Walk", hero = "npc_dota_hero_clinkz" },
        dark_willow_shadow_realm = { mode = "off", raw = 0, kind = "ability", label = "Shadow Realm", hero = "npc_dota_hero_dark_willow" },
        dawnbreaker_fire_wreath = { mode = "always", raw = 2, kind = "ability", label = "Starbreaker", hero = "npc_dota_hero_dawnbreaker" },
        dazzle_shallow_grave = { mode = "lethal", raw = 1, kind = "ability", label = "Shallow Grave", hero = "npc_dota_hero_dazzle" },
        disruptor_glimpse = { mode = "off", raw = 0, kind = "ability", label = "Glimpse", hero = "npc_dota_hero_disruptor" },
        dragon_knight_dragon_tail = { mode = "always", raw = 2, kind = "ability", label = "Dragon Tail", hero = "npc_dota_hero_dragon_knight" },
        earthshaker_enchant_totem = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "Enchant Totem",
            hero = "npc_dota_hero_earthshaker",
            in_dodge_spells = true,
            in_dodge_stats = true,
        },
        ember_spirit_activate_fire_remnant = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "Activate Fire Remnant",
            hero = "npc_dota_hero_ember_spirit",
        },
        ember_spirit_flame_guard = { mode = "always", raw = 2, kind = "ability", label = "Flame Guard", hero = "npc_dota_hero_ember_spirit" },
        ember_spirit_sleight_of_fist = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Sleight of Fist",
            hero = "npc_dota_hero_ember_spirit",
        },
        enchantress_bunny_hop = { mode = "off", raw = 0, kind = "ability", label = "Sproink", hero = "npc_dota_hero_enchantress" },
        enchantress_natures_attendants = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "Nature's Attendants",
            hero = "npc_dota_hero_enchantress",
        },
        faceless_void_time_walk = { mode = "off", raw = 0, kind = "ability", label = "Time Walk", hero = "npc_dota_hero_faceless_void" },
        grimstroke_ink_creature = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Phantom's Embrace",
            hero = "npc_dota_hero_grimstroke",
        },
        hoodwink_decoy = { mode = "always", raw = 2, kind = "ability", label = "Decoy", hero = "npc_dota_hero_hoodwink" },
        huskar_berserkers_blood = { mode = "off", raw = 0, kind = "ability", label = "Berserker's Blood", hero = "npc_dota_hero_huskar" },
        huskar_inner_fire = { mode = "off", raw = 0, kind = "ability", label = "Inner Fire", hero = "npc_dota_hero_huskar" },
        invoker_cold_snap = { mode = "always", raw = 2, kind = "ability", label = "Cold Snap", hero = "npc_dota_hero_invoker" },
        invoker_ghost_walk = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Ghost Walk",
            hero = "npc_dota_hero_invoker",
            priority = 14,
        },
        invoker_tornado = { mode = "always", raw = 2, kind = "ability", label = "Tornado", hero = "npc_dota_hero_invoker" },
        item_abyssal_blade = { mode = "always", raw = 2, kind = "item", label = "Abyssal Blade" },
        item_armlet = { mode = "always", raw = 2, kind = "item", label = "Armlet of Mordiggian", priority = 21 },
        item_bfury = { mode = "always", raw = 2, kind = "item", label = "Battle Fury" },
        item_black_king_bar = { mode = "off", raw = 0, kind = "item", label = "Black King Bar", priority = 10 },
        item_blade_mail = { mode = "always", raw = 2, kind = "item", label = "Blade Mail", priority = 22 },
        item_blink = { mode = "always", raw = 2, kind = "item", label = "Blink Dagger", priority = 6 },
        item_bloodthorn = { mode = "always", raw = 2, kind = "item", label = "Bloodthorn" },
        item_book_of_shadows = { mode = "off", raw = 0, kind = "item", label = "Book of Shadows" },
        item_bottle = { mode = "always", raw = 2, kind = "item", label = "Bottle", priority = 24 },
        item_caduceus = { mode = "off", raw = 0, kind = "item", label = "Caduceus" },
        ["item_caduceus@enemy"] = { mode = "off", raw = 0, kind = "item", label = "Caduceus", variant = "enemy" },
        item_cheese = { mode = "lethal", raw = 1, kind = "item", label = "Cheese" },
        item_crellas_crozier = { mode = "always", raw = 2, kind = "item", label = "Crella's Crozier", priority = 15 },
        item_crimson_guard = { mode = "always", raw = 2, kind = "item", label = "Crimson Guard" },
        item_cyclone = { mode = "always", raw = 2, kind = "item", label = "Eul's Scepter of Divinity", priority = 18 },
        ["item_cyclone@enemy"] = { mode = "always", raw = 2, kind = "item", label = "Eul's Scepter of Divinity", variant = "enemy" },
        item_disperser = { mode = "always", raw = 2, kind = "item", label = "Disperser", priority = 7 },
        item_ethereal_blade = { mode = "lethal", raw = 1, kind = "item", label = "Ethereal Blade", priority = 5 },
        item_faerie_fire = { mode = "lethal", raw = 1, kind = "item", label = "Faerie Fire", priority = 29 },
        item_fallen_sky = { mode = "always", raw = 2, kind = "item", label = "Fallen Sky" },
        item_famango = { mode = "lethal", raw = 1, kind = "item", label = "Healing Lotus" },
        item_flicker = { mode = "off", raw = 0, kind = "item", label = "Flicker", priority = 31 },
        item_force_staff = { mode = "off", raw = 0, kind = "item", label = "Force Staff" },
        ["item_force_staff@enemy"] = { mode = "off", raw = 0, kind = "item", label = "Force Staff", variant = "enemy" },
        item_ghost = { mode = "always", raw = 2, kind = "item", label = "Ghost Scepter", priority = 4 },
        item_glimmer_cape = { mode = "always", raw = 2, kind = "item", label = "Glimmer Cape" },
        item_great_famango = { mode = "lethal", raw = 1, kind = "item", label = "Great Healing Lotus" },
        item_greater_famango = { mode = "lethal", raw = 1, kind = "item", label = "Greater Healing Lotus" },
        item_guardian_greaves = { mode = "always", raw = 2, kind = "item", label = "Guardian Greaves", priority = 11 },
        item_gungir = { mode = "off", raw = 0, kind = "item", label = "Gleipnir" },
        item_harpoon = { mode = "always", raw = 2, kind = "item", label = "Harpoon", priority = 8 },
        item_heavens_halberd = { mode = "off", raw = 0, kind = "item", label = "Heaven's Halberd" },
        item_heavy_blade = { mode = "always", raw = 2, kind = "item", label = "Witchbane", priority = 19 },
        item_holy_locket = { mode = "lethal", raw = 1, kind = "item", label = "Holy Locket" },
        item_hurricane_pike = { mode = "off", raw = 0, kind = "item", label = "Hurricane Pike" },
        ["item_hurricane_pike@enemy"] = { mode = "off", raw = 0, kind = "item", label = "Hurricane Pike", variant = "enemy" },
        item_idol_of_screeauk = { mode = "always", raw = 2, kind = "item", label = "Idol of Scree'auk", priority = 13 },
        item_invis_sword = { mode = "always", raw = 2, kind = "item", label = "Shadow Blade" },
        item_lotus_orb = { mode = "always", raw = 2, kind = "item", label = "Lotus Orb" },
        item_magic_stick = { mode = "lethal", raw = 1, kind = "item", label = "Magic Stick" },
        item_magic_wand = { mode = "lethal", raw = 1, kind = "item", label = "Magic Wand" },
        item_manta = { mode = "always", raw = 2, kind = "item", label = "Manta Style", priority = 17 },
        item_mask_of_madness = { mode = "always", raw = 2, kind = "item", label = "Mask of Madness" },
        item_mekansm = { mode = "lethal", raw = 1, kind = "item", label = "Mekansm" },
        item_metamorphic_mandible = { mode = "always", raw = 2, kind = "item", label = "Metamorphic Mandible", priority = 12 },
        item_minotaur_horn = { mode = "always", raw = 2, kind = "item", label = "Minotaur Horn" },
        item_mjollnir = { mode = "always", raw = 2, kind = "item", label = "Mjollnir" },
        item_orchid = { mode = "always", raw = 2, kind = "item", label = "Orchid Malevolence" },
        item_pavise = { mode = "always", raw = 2, kind = "item", label = "Pavise" },
        item_pipe = { mode = "always", raw = 2, kind = "item", label = "Pipe of Insight" },
        item_polliwog_charm = { mode = "always", raw = 2, kind = "item", label = "Pollywog Charm", priority = 9 },
        item_psychic_headband = { mode = "off", raw = 0, kind = "item", label = "Psychic Headband" },
        item_quelling_blade = { mode = "always", raw = 2, kind = "item", label = "Quelling Blade", priority = 1 },
        item_rod_of_atos = { mode = "off", raw = 0, kind = "item", label = "Rod of Atos" },
        item_satanic = { mode = "always", raw = 2, kind = "item", label = "Satanic", priority = 20 },
        item_sheepstick = { mode = "always", raw = 2, kind = "item", label = "Scythe of Vyse", priority = 30 },
        item_skypiercer = { mode = "off", raw = 0, kind = "item", label = "Skypiercer" },
        item_smoke_of_deceit = { mode = "off", raw = 0, kind = "item", label = "Smoke of Deceit", priority = 26 },
        item_sphere = { mode = "always", raw = 2, kind = "item", label = "Linken's Sphere" },
        item_tango = { mode = "always", raw = 2, kind = "item", label = "Tango" },
        item_wind_waker = { mode = "always", raw = 2, kind = "item", label = "Wind Waker", priority = 16 },
        ["item_wind_waker@enemy"] = { mode = "always", raw = 2, kind = "item", label = "Wind Waker", variant = "enemy" },
        juggernaut_blade_fury = { mode = "always", raw = 2, kind = "ability", label = "Blade Fury", hero = "npc_dota_hero_juggernaut" },
        kez_echo_slash = { mode = "always", raw = 2, kind = "ability", label = "Echo Slash", hero = "npc_dota_hero_kez" },
        kez_falcon_rush = { mode = "always", raw = 2, kind = "ability", label = "Falcon Rush", hero = "npc_dota_hero_kez" },
        kez_grappling_claw = { mode = "off", raw = 0, kind = "ability", label = "Grappling Claw", hero = "npc_dota_hero_kez" },
        kez_raptor_dance = { mode = "off", raw = 0, kind = "ability", label = "Raptor Dance", hero = "npc_dota_hero_kez" },
        kez_ravens_veil = { mode = "off", raw = 0, kind = "ability", label = "Raven's Veil", hero = "npc_dota_hero_kez" },
        kez_shodo_sai = { mode = "always", raw = 2, kind = "ability", label = "Shodo Sai", hero = "npc_dota_hero_kez" },
        largo_catchy_lick = { mode = "always", raw = 2, kind = "ability", label = "Catchy Lick", hero = "npc_dota_hero_largo" },
        legion_commander_press_the_attack = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Press The Attack",
            hero = "npc_dota_hero_legion_commander",
        },
        leshrac_greater_lightning_storm = { mode = "always", raw = 2, kind = "ability", label = "Nihilism", hero = "npc_dota_hero_leshrac" },
        lich_frost_shield = { mode = "always", raw = 2, kind = "ability", label = "Frost Shield", hero = "npc_dota_hero_lich" },
        lich_sinister_gaze = { mode = "off", raw = 0, kind = "ability", label = "Sinister Gaze", hero = "npc_dota_hero_lich" },
        life_stealer_infest = { mode = "off", raw = 0, kind = "ability", label = "Infest", hero = "npc_dota_hero_life_stealer" },
        life_stealer_rage = { mode = "always", raw = 2, kind = "ability", label = "Rage", hero = "npc_dota_hero_life_stealer" },
        life_stealer_unfettered = { mode = "always", raw = 2, kind = "ability", label = "Unfettered", hero = "npc_dota_hero_life_stealer" },
        lina_flame_cloak = { mode = "always", raw = 2, kind = "ability", label = "Flame Cloak", hero = "npc_dota_hero_lina" },
        lion_mana_drain = { mode = "always", raw = 2, kind = "ability", label = "Mana Drain", hero = "npc_dota_hero_lion" },
        lion_voodoo = { mode = "always", raw = 2, kind = "ability", label = "Hex", hero = "npc_dota_hero_lion" },
        lone_druid_savage_roar = { mode = "always", raw = 2, kind = "ability", label = "Savage Roar", hero = "npc_dota_hero_lone_druid" },
        marci_bodyguard = { mode = "always", raw = 2, kind = "ability", label = "Bodyguard", hero = "npc_dota_hero_marci" },
        meepo_petrify = { mode = "lethal", raw = 1, kind = "ability", label = "Dig", hero = "npc_dota_hero_meepo", priority = 3 },
        monkey_king_mischief = { mode = "always", raw = 2, kind = "ability", label = "Mischief", hero = "npc_dota_hero_monkey_king" },
        monkey_king_transfiguration = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Changing of the Guard",
            hero = "npc_dota_hero_monkey_king",
        },
        morphling_morph_str = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Attribute Shift (Strength Gain)",
            hero = "npc_dota_hero_morphling",
        },
        morphling_waveform = { mode = "off", raw = 0, kind = "ability", label = "Waveform", hero = "npc_dota_hero_morphling" },
        muerta_pierce_the_veil = { mode = "off", raw = 0, kind = "ability", label = "Pierce the Veil", hero = "npc_dota_hero_muerta" },
        naga_siren_mirror_image = { mode = "always", raw = 2, kind = "ability", label = "Mirror Image", hero = "npc_dota_hero_naga_siren" },
        necrolyte_ghost_shroud = { mode = "always", raw = 2, kind = "ability", label = "Ghost Shroud", hero = "npc_dota_hero_necrolyte" },
        night_stalker_crippling_fear = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Crippling Fear",
            hero = "npc_dota_hero_night_stalker",
        },
        nyx_assassin_spiked_carapace = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Spiked Carapace",
            hero = "npc_dota_hero_nyx_assassin",
        },
        obsidian_destroyer_astral_imprisonment = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Astral Imprisonment",
            hero = "npc_dota_hero_obsidian_destroyer",
            priority = 27,
        },
        ["obsidian_destroyer_astral_imprisonment@enemy"] = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Astral Imprisonment",
            hero = "npc_dota_hero_obsidian_destroyer",
            variant = "enemy",
        },
        obsidian_destroyer_objurgation = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Objurgation",
            hero = "npc_dota_hero_obsidian_destroyer",
            priority = 28,
        },
        ogre_magi_smash = { mode = "always", raw = 2, kind = "ability", label = "Fire Shield", hero = "npc_dota_hero_ogre_magi" },
        omniknight_martyr = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Repel",
            hero = "npc_dota_hero_omniknight",
            priority = 23,
        },
        oracle_false_promise = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "False Promise",
            hero = "npc_dota_hero_oracle",
            priority = 33,
        },
        oracle_fates_edict = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Fate's Edict",
            hero = "npc_dota_hero_oracle",
            priority = 32,
        },
        pangolier_rollup = { mode = "always", raw = 2, kind = "ability", label = "Roll Up", hero = "npc_dota_hero_pangolier" },
        phantom_assassin_blur = { mode = "always", raw = 2, kind = "ability", label = "Blur", hero = "npc_dota_hero_phantom_assassin" },
        phantom_lancer_doppelwalk = { mode = "always", raw = 2, kind = "ability", label = "Doppelganger", hero = "npc_dota_hero_phantom_lancer" },
        phantom_lancer_juxtapose = { mode = "always", raw = 2, kind = "ability", label = "Juxtapose", hero = "npc_dota_hero_phantom_lancer" },
        phoenix_supernova = { mode = "off", raw = 0, kind = "ability", label = "Supernova", hero = "npc_dota_hero_phoenix" },
        puck_ethereal_jaunt = { mode = "off", raw = 0, kind = "ability", label = "Ethereal Jaunt", hero = "npc_dota_hero_puck" },
        puck_phase_shift = { mode = "always", raw = 2, kind = "ability", label = "Phase Shift", hero = "npc_dota_hero_puck" },
        puck_waning_rift = { mode = "off", raw = 0, kind = "ability", label = "Waning Rift", hero = "npc_dota_hero_puck" },
        ["puck_waning_rift@enemy"] = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Waning Rift",
            hero = "npc_dota_hero_puck",
            variant = "enemy",
        },
        pudge_flesh_heap = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Meat Shield",
            hero = "npc_dota_hero_pudge",
            priority = 25,
        },
        pugna_decrepify = { mode = "always", raw = 2, kind = "ability", label = "Decrepify", hero = "npc_dota_hero_pugna" },
        queenofpain_blink = { mode = "off", raw = 0, kind = "ability", label = "Blink", hero = "npc_dota_hero_queenofpain" },
        riki_tricks_of_the_trade = { mode = "always", raw = 2, kind = "ability", label = "Tricks of the Trade", hero = "npc_dota_hero_riki" },
        ringmaster_funhouse_mirror = { mode = "always", raw = 2, kind = "ability", label = "Funhouse Mirror", hero = "npc_dota_hero_ringmaster" },
        ringmaster_tame_the_beasts = { mode = "always", raw = 2, kind = "ability", label = "Tame the Beasts", hero = "npc_dota_hero_ringmaster" },
        ringmaster_the_box = { mode = "always", raw = 2, kind = "ability", label = "Escape Act", hero = "npc_dota_hero_ringmaster" },
        rubick_telekinesis = { mode = "always", raw = 2, kind = "ability", label = "Telekinesis", hero = "npc_dota_hero_rubick" },
        sandking_burrowstrike = { mode = "off", raw = 0, kind = "ability", label = "Burrowstrike", hero = "npc_dota_hero_sand_king" },
        ["sandking_burrowstrike@enemy"] = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "Burrowstrike",
            hero = "npc_dota_hero_sand_king",
            variant = "enemy",
        },
        sandking_sand_storm = { mode = "always", raw = 2, kind = "ability", label = "Sand Storm", hero = "npc_dota_hero_sand_king" },
        shadow_demon_demonic_cleanse = { mode = "off", raw = 0, kind = "ability", label = "Demonic Cleanse", hero = "npc_dota_hero_shadow_demon" },
        shadow_demon_disruption = { mode = "always", raw = 2, kind = "ability", label = "Disruption", hero = "npc_dota_hero_shadow_demon" },
        ["shadow_demon_disruption@enemy"] = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Disruption",
            hero = "npc_dota_hero_shadow_demon",
            variant = "enemy",
        },
        shadow_shaman_voodoo = { mode = "always", raw = 2, kind = "ability", label = "Hex", hero = "npc_dota_hero_shadow_shaman" },
        shredder_reactive_armor = { mode = "always", raw = 2, kind = "ability", label = "Reactive Armor", hero = "npc_dota_hero_shredder" },
        silencer_global_silence = { mode = "off", raw = 0, kind = "ability", label = "Global Silence", hero = "npc_dota_hero_silencer" },
        skywrath_mage_ancient_seal = { mode = "always", raw = 2, kind = "ability", label = "Ancient Seal", hero = "npc_dota_hero_skywrath_mage" },
        slark_dark_pact = { mode = "always", raw = 2, kind = "ability", label = "Dark Pact", hero = "npc_dota_hero_slark" },
        slark_depth_shroud = { mode = "off", raw = 0, kind = "ability", label = "Depth Shroud", hero = "npc_dota_hero_slark" },
        slark_shadow_dance = { mode = "off", raw = 0, kind = "ability", label = "Shadow Dance", hero = "npc_dota_hero_slark" },
        spectre_dispersion = { mode = "always", raw = 2, kind = "ability", label = "Dispersion", hero = "npc_dota_hero_spectre" },
        spirit_breaker_bulldoze = { mode = "always", raw = 2, kind = "ability", label = "Bulldoze", hero = "npc_dota_hero_spirit_breaker" },
        spirit_breaker_planar_pocket = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Planar Pocket",
            hero = "npc_dota_hero_spirit_breaker",
        },
        storm_spirit_ball_lightning = { mode = "off", raw = 0, kind = "ability", label = "Ball Lightning", hero = "npc_dota_hero_storm_spirit" },
        storm_spirit_electric_vortex = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Electric Vortex",
            hero = "npc_dota_hero_storm_spirit",
        },
        sven_storm_bolt = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Storm Hammer",
            hero = "npc_dota_hero_sven",
            in_dodge_stats = true,
        },
        sven_warcry = { mode = "always", raw = 2, kind = "ability", label = "Warcry", hero = "npc_dota_hero_sven" },
        techies_reactive_tazer = { mode = "always", raw = 2, kind = "ability", label = "Reactive Tazer", hero = "npc_dota_hero_techies" },
        templar_assassin_meld = { mode = "always", raw = 2, kind = "ability", label = "Meld", hero = "npc_dota_hero_templar_assassin" },
        templar_assassin_refraction = { mode = "always", raw = 2, kind = "ability", label = "Refraction", hero = "npc_dota_hero_templar_assassin" },
        tinker_warp_grenade = { mode = "always", raw = 2, kind = "ability", label = "Warp Flare", hero = "npc_dota_hero_tinker" },
        tiny_toss = { mode = "off", raw = 0, kind = "ability", label = "Toss", hero = "npc_dota_hero_tiny" },
        treant_living_armor = { mode = "always", raw = 2, kind = "ability", label = "Living Armor", hero = "npc_dota_hero_treant" },
        troll_warlord_battle_trance = { mode = "off", raw = 0, kind = "ability", label = "Battle Trance", hero = "npc_dota_hero_troll_warlord" },
        tusk_snowball = { mode = "off", raw = 0, kind = "ability", label = "Snowball", hero = "npc_dota_hero_tusk" },
        ursa_enrage = { mode = "off", raw = 0, kind = "ability", label = "Enrage", hero = "npc_dota_hero_ursa" },
        vengefulspirit_magic_missile = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Magic Missile",
            hero = "npc_dota_hero_vengefulspirit",
            in_dodge_stats = true,
        },
        vengefulspirit_nether_swap = { mode = "off", raw = 0, kind = "ability", label = "Nether Swap", hero = "npc_dota_hero_vengefulspirit" },
        visage_gravekeepers_cloak = { mode = "always", raw = 2, kind = "ability", label = "Gravekeeper's Cloak", hero = "npc_dota_hero_visage" },
        visage_silent_as_the_grave = { mode = "always", raw = 2, kind = "ability", label = "Silent as the Grave", hero = "npc_dota_hero_visage" },
        void_spirit_astral_step = {
            mode = "off",
            raw = 0,
            kind = "ability",
            label = "Astral Step",
            hero = "npc_dota_hero_void_spirit",
            in_dodge_stats = true,
        },
        void_spirit_dissimilate = { mode = "always", raw = 2, kind = "ability", label = "Dissimilate", hero = "npc_dota_hero_void_spirit" },
        weaver_shukuchi = { mode = "always", raw = 2, kind = "ability", label = "Shukuchi", hero = "npc_dota_hero_weaver" },
        weaver_time_lapse = { mode = "off", raw = 0, kind = "ability", label = "Time Lapse", hero = "npc_dota_hero_weaver" },
        windrunner_windrun = { mode = "always", raw = 2, kind = "ability", label = "Windrun", hero = "npc_dota_hero_windrunner" },
        winter_wyvern_cold_embrace = { mode = "always", raw = 2, kind = "ability", label = "Cold Embrace", hero = "npc_dota_hero_winter_wyvern" },
        witch_doctor_voodoo_switcheroo = {
            mode = "always",
            raw = 2,
            kind = "ability",
            label = "Voodoo Switcheroo",
            hero = "npc_dota_hero_witch_doctor",
        },
    },
}

DodgeStats.names = {}
DodgeStats.rules = {}
for _, spec in ipairs(SafeguardRules.dodge_stats) do
    DodgeStats.names[spec.name] = spec.id
    DodgeStats.rules[#DodgeStats.rules + 1] = { spec.id, spec.icon, true }
end

local K = {
    VERSION = "v1.0.2",
    DB_KEY = "meepo_pro",
    UPD_FILE = "OpenAI Five Meepo.lua",
    UPD_LOCAL_FILES = {
        "OpenAI Five Meepo.lua",
        "OpenAI.Five.Meepo.lua",
        "OpenAI_Five_Meepo.lua",
        "openai-five-meepo.lua",
    },
    UPD_CHECK_SEC = 1800,
    UPD_MIN_BYTES = 200000,
    UPD_MIRRORS = {
        { name = "GitHub Raw", base = "https://raw.githubusercontent.com/Tambov68/openai-five-meepo/", bust = true },
        { name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/Tambov68/openai-five-meepo@", bust = false },
        { name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/Tambov68/openai-five-meepo@", bust = false },
        { name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/Tambov68/openai-five-meepo@", bust = false },
    },
    UPDATE_NOTES = {
        en = { "Auto-updater now recognizes files downloaded from GitHub Releases with dots in the filename (OpenAI.Five.Meepo.lua)." },
        ru = { "Автообновление теперь подхватывает файл из GitHub Releases с точками в имени (OpenAI.Five.Meepo.lua)." },
    },
    NET = "meepo_earthbind",
    POOF = "meepo_poof",
    TP = "item_tpscroll",
    DIG = "meepo_petrify",
    CARRY = "meepo_divided_we_stand",
    FLING = "meepo_fling_release",
    RANSACK = "meepo_ransack",
    MOD_DIG = "modifier_meepo_petrify",
    MOD_DUEL = "modifier_legion_commander_duel",
    MOD_BM = "modifier_item_blade_mail_reflect",
    MOD_FLING_SLOW = { "modifier_meepo_fling_slow" },
    MOD_SPREAD = {
        "modifier_dark_willow_cursed_crown",
        "modifier_winter_wyvern_winters_curse_aura",
        "modifier_winter_wyvern_winters_curse",
        "modifier_lich_chain_frost_slow",
        "modifier_venomancer_noxious_plague_primary",
        "modifier_venomancer_noxious_plague_secondary",
        "modifier_enigma_black_hole_pull",
        "modifier_grimstroke_soul_chain",
        "modifier_kunkka_x_marks_the_spot",
        "modifier_techies_sticky_bomb_countdown",
    },
    MOD_TAUNT = {
        "modifier_axe_berserkers_call",
        "modifier_winter_wyvern_winters_curse",
        "modifier_winter_wyvern_winters_curse_aura",
        "modifier_dark_willow_debuff_fear",
        "modifier_dark_willow_terrorize",
        "modifier_nevermore_requiem_fear",
        "modifier_lone_druid_savage_roar",
    },
    MOD_HARD_CC = {
        "modifier_bex_madness_debuff",
        "modifier_bex_madness_debuff_attack_logic",
        "modifier_legion_commander_duel",
        "modifier_pudge_dismember",
        "modifier_bane_fiends_grip",
        "modifier_enigma_black_hole_pull",
        "modifier_batrider_flaming_lasso",
        "modifier_beastmaster_primal_roar_stun",
        "modifier_nevermore_requiem_fear",
        "modifier_dark_willow_terrorize",
        "modifier_lone_druid_savage_roar",
    },
    MOD_DISPEL_DANGER = {
        "modifier_nevermore_requiem_fear",
        "modifier_dark_willow_terrorize",
        "modifier_lone_druid_savage_roar",
        "modifier_item_spirit_vessel_damage",
        "modifier_venomancer_venomous_gale",
    },
    MOD_TP = { "modifier_teleporting", "modifier_teleporting_visual", "modifier_furion_teleporting" },
    ICON_MEEPO = "panorama/images/heroes/icons/npc_dota_hero_meepo_png.vtex_c",
    PORTRAIT_MEEPO = "panorama/images/heroes/npc_dota_hero_meepo_png.vtex_c",
    ICON_NET = "panorama/images/spellicons/meepo_earthbind_png.vtex_c",
    ICON_POOF = "panorama/images/spellicons/meepo_poof_png.vtex_c",
    ICON_DIG = "panorama/images/spellicons/meepo_petrify_png.vtex_c",
    ICON_GROUP = "panorama/images/spellicons/meepo_divided_we_stand_png.vtex_c",
    ICON_FARM = "panorama/images/hud/reborn/gold_small_psd.vtex_c",
    ICON_ANCHOR = "panorama/images/hud/reborn/pin_icon_psd.vtex_c",
    ICON_SHARD = "panorama/images/spellicons/meepo_megameepo_png.vtex_c",
    ICON_TP = "panorama/images/items/tpscroll_png.vtex_c",
    ICON_BKB = "panorama/images/items/black_king_bar_png.vtex_c",
    ICON_BLINK = "panorama/images/items/blink_png.vtex_c",
    BLINKS = { "item_blink", "item_swift_blink", "item_overwhelming_blink", "item_arcane_blink" },
    ITEMS = {
        "item_blink",
        "item_swift_blink",
        "item_overwhelming_blink",
        "item_arcane_blink",
        "item_sheepstick",
        "item_abyssal_blade",
        "item_bloodthorn",
        "item_orchid",
        "item_disperser",
        "item_diffusal_blade",
        "item_gungir",
        "item_rod_of_atos",
        "item_harpoon",
        "item_ethereal_blade",
        "item_manta",
        "item_phase_boots",
        "item_mjollnir",
        "item_blade_mail",
    },
    LINKEN_BREAKERS = {
        "item_diffusal_blade",
        "item_disperser",
        "item_rod_of_atos",
        "item_orchid",
        "item_bloodthorn",
        "item_ethereal_blade",
        "item_harpoon",
        "item_sheepstick",
        "item_abyssal_blade",
    },
    HUD_LAYOUTS = { "mc_hud_cols", "mc_hud_rows", "mc_hud_compact", "mc_pro_layout", "mc_hud_dota" },
    HUD_PRO = 3,
    HUD_VERTICAL = 1,
    HUD_COMPACT = 2,
    HUD_DOTA = 4,
    PERF_REFRESH = 1,
    MEEPO_DOTA = {
        { name = "dota_ability_quick_cast", kind = "bool", value = true },
        { name = "dota_quickcast_onkeydown", kind = "bool", value = true },
        { name = "dota_player_units_auto_attack_mode", kind = "int", value = 1 },
        { name = "dota_summoned_units_auto_attack_mode_2", kind = "int", value = 0 },
        { name = "dota_player_add_summoned_to_selection", kind = "bool", value = false },
        { name = "dota_selection_groups", kind = "bool", value = true },
    },
}

ui.updater.state = {
    status = "idle",
    latest = nil,
    current_notes = nil,
    remote_notes = nil,
    card_open = false,
    card_mode = "whatsnew",
    card_opened_at = 0,
    card_rect = nil,
    buttons = {},
    mouse_down = false,
    down_button = nil,
    first_check = true,
    started_at = os.clock(),
    next_check = 0,
    last_tick = 0,
    auto_shown = nil,
    notified = nil,
    pending_reload = false,
    reload_at = nil,
    reload_auto = false,
    post_checked = false,
    request_id = 0,
    skip_loaded = false,
    layout_cache = nil,
    stack_db_at = 0,
    stack_db_h = 0,
    stack_opened_at = 0,
}

function ui.updater.parse_version(text)
    local major, minor, patch = tostring(text or ""):match("^%s*v?(%d+)%.(%d+)%.(%d+)%s*$")
    if not major then return end
    return { tonumber(major), tonumber(minor), tonumber(patch) }
end

function ui.updater.compare_versions(a, b)
    if not a or not b then return nil end
    for i = 1, 3 do
        if a[i] < b[i] then return -1 end
        if a[i] > b[i] then return 1 end
    end
    return 0
end

function ui.updater.path_safe(path)
    if type(path) ~= "string" or path == "" or path:find("..", 1, true) then return false end
    for i = 1, #path do
        local byte = path:byte(i)
        if byte < 32 or byte > 126 then return false end
    end
    return true
end

function ui.updater.read_file(path)
    if not ui.updater.path_safe(path) or not io or type(io.open) ~= "function" then return nil end
    local file = io.open(path, "rb")
    if not file then return nil end
    local body = file:read("*a")
    file:close()
    return body
end

function ui.updater.can_open(path)
    if not ui.updater.path_safe(path) or not io or type(io.open) ~= "function" then return false end
    local file = io.open(path, "rb")
    if not file then return false end
    file:close()
    return true
end

function ui.updater.inspect_local(path)
    local body = ui.updater.read_file(path)
    if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then return nil end
    if not body:find("Tambov68/openai-five-meepo", 1, true) then return nil end
    return body:match('VERSION%s*=%s*"([^"]+)"') or ""
end

function ui.updater.script_path()
    if type(debug) == "table" and type(debug.getinfo) == "function" then
        local info = debug.getinfo(1, "S")
        local source = type(info) == "table" and info.source or nil
        if type(source) == "string" and source:sub(1, 1) == "@" then
            local current = source:sub(2):gsub("\\", "/")
            local leaf = current:match("[sS][cC][rR][iI][pP][tT][sS]/([^/]+%.lua)$")
            if leaf then
                local rel_leaf = "scripts/" .. leaf
                if ui.updater.inspect_local(rel_leaf) ~= nil then return rel_leaf end
            end
            if current:lower():find("scripts/", 1, true) and current:lower():sub(-4) == ".lua" then
                if ui.updater.inspect_local(current) ~= nil then return current end
            end
        end
    end
    local root = ""
    if Engine and type(Engine.GetCheatDirectory) == "function" then
        root = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
    end
    local names = {}
    for _, name in ipairs(K.UPD_LOCAL_FILES) do
        names[#names + 1] = name
    end
    for index = 1, 5 do
        names[#names + 1] = string.format("OpenAI Five Meepo (%d).lua", index)
        names[#names + 1] = string.format("OpenAI.Five.Meepo (%d).lua", index)
    end
    local fallback = nil
    for _, name in ipairs(names) do
        local relative = "scripts/" .. name
        local ver = ui.updater.inspect_local(relative)
        if ver == K.VERSION then return relative end
        if ver ~= nil and fallback == nil then fallback = relative end
        if root ~= "" then
            local absolute = root .. "/" .. relative
            local abs_ver = ui.updater.inspect_local(absolute)
            if abs_ver == K.VERSION then return absolute end
            if abs_ver ~= nil and fallback == nil then fallback = absolute end
        end
    end
    return fallback
end

function ui.updater.write_file(path, body)
    if not ui.updater.path_safe(path) or type(body) ~= "string" then return false end
    local original = ui.updater.read_file(path)
    if type(original) ~= "string" or #original == 0 then return false end
    local backup = path .. ".backup"
    local backup_file = io.open(backup, "wb")
    if not backup_file then return false end
    local backup_write = backup_file:write(original)
    local backup_flush = backup_file:flush()
    local backup_close = backup_file:close()
    if not backup_write or not backup_flush or not backup_close or ui.updater.read_file(backup) ~= original then
        return false
    end
    local temporary = path .. ".tmp"
    local temporary_file = io.open(temporary, "wb")
    if not temporary_file then return false end
    local temporary_write = temporary_file:write(body)
    local temporary_flush = temporary_file:flush()
    local temporary_close = temporary_file:close()
    if not temporary_write or not temporary_flush or not temporary_close or ui.updater.read_file(temporary) ~= body then
        if os and type(os.remove) == "function" then os.remove(temporary) end
        return false
    end
    local replaced = false
    if os and type(os.rename) == "function" then
        replaced = os.rename(temporary, path) == true
    end
    if not replaced and os and type(os.remove) == "function" and type(os.rename) == "function" then
        if os.remove(path) == true then replaced = os.rename(temporary, path) == true end
    end
    if replaced and ui.updater.read_file(path) == body then return true end
    if os and type(os.remove) == "function" then os.remove(temporary) end
    local restore = io.open(path, "wb")
    if restore then
        restore:write(original)
        restore:flush()
        restore:close()
    end
    return false
end

function ui.updater.kv_get(key, default)
    local storage = Utils.storage()
    local value = storage and storage["updater_" .. key]
    if value ~= nil and value ~= "" then return value end
    return default
end

function ui.updater.kv_set(key, value)
    local storage = Utils.storage()
    if not storage then return end
    local name = "updater_" .. key
    if value == nil or value == "" then
        storage[name] = nil
    else
        storage[name] = value
    end
end

function ui.updater.mirror_url(mirror, ref, file)
    local encoded_file = file:gsub(" ", "%%20")
    local url = mirror.base .. ref .. "/" .. encoded_file
    if mirror.bust and ref == "main" and os and type(os.time) == "function" then
        url = url .. "?t=" .. tostring(math.floor(os.time()))
    end
    return url
end

function ui.updater.fetch(urls, index, timeout, validate, on_done, is_stale)
    if is_stale and is_stale() then return end
    if not HTTP or type(HTTP.Request) ~= "function" then
        on_done(false, "no_http")
        return
    end
    local url = urls[index]
    if not url then
        on_done(false, "no_url")
        return
    end
    local sent = HTTP.Request(
        "GET",
        url,
        { timeout = timeout or 8, headers = { ["User-Agent"] = "Umbrella-OpenAIFiveMeepo" } },
        function(response)
            if is_stale and is_stale() then return end
            local body = response and response.response or nil
            local ok = response and tonumber(response.code) == 200 and type(body) == "string" and #body > 0
            if ok and validate then ok = validate(body) == true end
            if ok then
                on_done(true, body)
                return
            end
            if index < #urls then
                ui.updater.fetch(urls, index + 1, timeout, validate, on_done, is_stale)
                return
            end
            on_done(false, response and (response.error_message or tostring(response.code or "error")) or "error")
        end,
        "mc_upd_" .. tostring(ui.updater.state.request_id) .. "_" .. tostring(index)
    )
    if sent == false then
        if index < #urls then
            ui.updater.fetch(urls, index + 1, timeout, validate, on_done, is_stale)
        else
            on_done(false, "send_failed")
        end
    end
end

function ui.updater.parse_changelog(body, target_version)
    if type(body) ~= "string" or #body == 0 then return nil end
    local ru, en = {}, {}
    local target = ui.updater.parse_version(target_version)
    local in_target, matched, language = false, false, nil
    for raw in body:gmatch("[^\r\n]+") do
        local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
        local header = line:match("^%[(.-)%]$")
        if header then
            local header_version = ui.updater.parse_version(header)
            if target and header_version and ui.updater.compare_versions(header_version, target) == 0 then
                in_target, matched, language = true, true, nil
            elseif not matched then
                in_target, matched, language = true, true, nil
            elseif in_target then
                break
            end
        elseif in_target then
            local lower = line:lower()
            if lower == "ru:" then
                language = "ru"
            elseif lower == "en:" then
                language = "en"
            elseif language and (line:sub(1, 1) == "-" or line:sub(1, 1) == "*") then
                local note = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
                local list = language == "ru" and ru or en
                if note ~= "" and #list < 8 then list[#list + 1] = note end
            end
        end
    end
    if #ru == 0 and #en == 0 then return nil end
    if #ru == 0 then ru = en end
    if #en == 0 then en = ru end
    return { ru = ru, en = en }
end

function ui.updater.fetch_changelog(target_version, on_done)
    local urls = {}
    for _, mirror in ipairs(K.UPD_MIRRORS) do
        urls[#urls + 1] = ui.updater.mirror_url(mirror, target_version, "changelog.txt")
    end
    for _, mirror in ipairs(K.UPD_MIRRORS) do
        urls[#urls + 1] = ui.updater.mirror_url(mirror, "main", "changelog.txt")
    end
    ui.updater.fetch(urls, 1, 6, function(body)
        return type(body) == "string" and #body > 0 and not body:find("^%s*<")
    end, function(ok, body)
        on_done(ok and ui.updater.parse_changelog(body, target_version) or nil)
    end)
end

function ui.updater.notes()
    local state = ui.updater.state
    local language = localization.GetLanguage()
    local notes
    if state.card_mode == "available" or state.card_mode == "downloading" or state.card_mode == "ready" then
        notes = state.remote_notes and state.remote_notes[language]
    else
        notes = state.current_notes and state.current_notes[language]
    end
    if type(notes) == "table" and #notes > 0 then return notes end
    return K.UPDATE_NOTES[language] or K.UPDATE_NOTES.en or { L("mc_upd_card_fallback") }
end

function ui.updater.open_card(mode)
    local state = ui.updater.state
    state.card_open = true
    state.card_mode = mode or "whatsnew"
    state.card_opened_at = os.clock()
    state.stack_opened_at = (os and type(os.time) == "function") and os.time() or math.floor(state.card_opened_at)
    state.mouse_down, state.down_button = false, nil
    state.layout_cache = nil
end

function ui.updater.stack_clear()
    local registry = _G and _G.__better_upd_cards
    if type(registry) == "table" then registry[K.DB_KEY] = nil end
    if type(db) == "userdata" or type(db) == "table" then
        db["__better_uc_" .. K.DB_KEY] = nil
    end
    local state = ui.updater.state
    state.stack_db_at, state.stack_db_h, state.stack_opened_at = 0, 0, 0
end

function ui.updater.stack_collect(clock)
    local cards, seen = {}, {}
    local now_epoch = (os and type(os.time) == "function") and os.time() or math.floor(clock)
    if type(db) == "userdata" or type(db) == "table" then
        local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", K.DB_KEY }
        local index = db["__better_uc_ids"]
        if type(index) == "string" and index ~= "" then
            for id in index:gmatch("[^,]+") do
                if id ~= "" then ids[#ids + 1] = id end
            end
        end
        for _, id in ipairs(ids) do
            if not seen[id] then
                seen[id] = true
                local raw = db["__better_uc_" .. id]
                if type(raw) == "string" then
                    local height, opened_at, timestamp = raw:match("^(%d+)|([%d%.]+)|(%d+)$")
                    height, opened_at, timestamp = tonumber(height), tonumber(opened_at), tonumber(timestamp)
                    if height and opened_at and timestamp and math.abs(now_epoch - timestamp) <= 3 then
                        cards[#cards + 1] = { id = id, h = height, opened_at = opened_at }
                    elseif timestamp and math.abs(now_epoch - timestamp) > 8 then
                        db["__better_uc_" .. id] = nil
                    end
                end
            end
        end
    end
    local registry = _G and _G.__better_upd_cards
    if type(registry) == "table" then
        for key, card in pairs(registry) do
            if type(card) == "table" and clock - (card.ts or 0) <= 0.45 then
                if type(card.id) == "string" and not seen[card.id] then
                    seen[card.id] = true
                    cards[#cards + 1] = { id = card.id, h = card.h or 240, opened_at = card.opened_at or 0 }
                end
            else
                registry[key] = nil
            end
        end
    end
    table.sort(cards, function(a, b)
        if a.opened_at ~= b.opened_at then return a.opened_at < b.opened_at end
        return a.id < b.id
    end)
    return cards
end

function ui.updater.stack_position(width, height, screen, clock)
    local state = ui.updater.state
    local opened_at = state.stack_opened_at
    if not opened_at or opened_at <= 0 then
        opened_at = (os and type(os.time) == "function") and os.time() or math.floor(clock)
        state.stack_opened_at = opened_at
    end
    if _G then
        if type(_G.__better_upd_cards) ~= "table" then _G.__better_upd_cards = {} end
        _G.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = width, h = height, opened_at = opened_at, ts = clock }
    end
    if (type(db) == "userdata" or type(db) == "table")
        and (clock - (state.stack_db_at or 0) >= 0.45 or state.stack_db_h ~= math.floor(height))
    then
        local current_ids = db["__better_uc_ids"]
        current_ids = type(current_ids) == "string" and current_ids or ""
        if not ("," .. current_ids .. ","):find("," .. K.DB_KEY .. ",", 1, true) then
            db["__better_uc_ids"] = current_ids == "" and K.DB_KEY or (current_ids .. "," .. K.DB_KEY)
        end
        state.stack_db_at, state.stack_db_h = clock, math.floor(height)
        local now_epoch = (os and type(os.time) == "function") and os.time() or math.floor(clock)
        db["__better_uc_" .. K.DB_KEY] = string.format("%d|%.2f|%d", math.floor(height), opened_at, now_epoch)
    end
    local cards = ui.updater.stack_collect(clock)
    local y, column = 64, 0
    for _, card in ipairs(cards) do
        if card.id == K.DB_KEY then break end
        local card_height = card.h or 240
        if y > 64 and y + card_height > screen.y - 24 then
            column, y = column + 1, 64
        end
        y = y + card_height + 12
    end
    if y > 64 and y + height > screen.y - 24 then
        column, y = column + 1, 64
    end
    return math.max(12, math.floor(screen.x - width - 20 - column * (width + 14))), y
end

function ui.updater.is_top_card()
    local cards = ui.updater.stack_collect(os.clock())
    return #cards == 0 or cards[#cards].id == K.DB_KEY
end

function ui.updater.refresh_ui()
    local state = ui.updater.state
    if not ui.upd_status then return end
    local mode = ui.upd_mode and ui.upd_mode:Get() or 0
    local text = string.format(L("mc_upd_st_idle"), K.VERSION)
    if state.status == "checking" then
        text = string.format(L("mc_upd_st_checking"), K.VERSION)
    elseif state.status == "downloading" then
        text = string.format(L("mc_upd_st_downloading"), tostring(state.latest or K.VERSION))
    elseif state.status == "available" then
        text = string.format(L("mc_upd_st_avail"), tostring(state.latest or K.VERSION))
    elseif state.status == "ready" then
        text = string.format(L("mc_upd_st_ready"), tostring(state.latest or K.VERSION))
    elseif state.status == "error" then
        text = string.format(L("mc_upd_st_err"), K.VERSION)
    elseif state.status == "write_error" then
        text = string.format(L("mc_upd_st_nowrite"), tostring(state.latest or K.VERSION))
    elseif mode == 2 then
        text = string.format(L("mc_upd_st_off"), K.VERSION)
    end
    ui.upd_status:ForceLocalization(text)
    if ui.upd_reload then ui.upd_reload:Visible(state.pending_reload == true) end
end

function ui.updater.validate_script(body, target_version)
    if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then return false end
    if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
    if body:find("^%s*<") then return false end
    local remote_version = body:match('VERSION%s*=%s*"([^"]+)"')
    local remote_tuple = ui.updater.parse_version(remote_version)
    local target_tuple = ui.updater.parse_version(target_version)
    if not remote_tuple or not target_tuple or ui.updater.compare_versions(remote_tuple, target_tuple) ~= 0 then return false end
    if not body:find("return%s+script%s*$") then return false end
    if type(load) == "function" and not load(body, "openai_five_meepo_update", "t") then return false end
    return true
end

function ui.updater.install(target_version, manual)
    local state = ui.updater.state
    local clock = os.clock()
    if state.status == "downloading" and clock - (state.busy_since or 0) <= 125 then return end
    state.request_id = state.request_id + 1
    local request_id = state.request_id
    state.status, state.busy_since, state.latest = "downloading", clock, target_version
    ui.updater.refresh_ui()
    local urls = {}
    for _, mirror in ipairs(K.UPD_MIRRORS) do
        urls[#urls + 1] = ui.updater.mirror_url(mirror, target_version, K.UPD_FILE)
    end
    ui.updater.fetch(urls, 1, 15, function(body)
        return ui.updater.validate_script(body, target_version)
    end, function(ok, body)
        if state.request_id ~= request_id then return end
        if not ok then
            state.status, state.error = "error", tostring(body or "download")
            ui.updater.refresh_ui()
            return
        end
        if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
        local path = ui.updater.script_path()
        local wrote = path ~= nil and ui.updater.write_file(path, body) and ui.updater.read_file(path) == body
        local relative = "scripts/" .. K.UPD_FILE
        if not wrote and relative ~= path then
            wrote = ui.updater.write_file(relative, body) and ui.updater.read_file(relative) == body
            if wrote then path = relative end
        end
        if not wrote then
            state.status, state.error = "write_error", tostring(path or "path")
            ui.updater.refresh_ui()
            return
        end
        ui.updater.kv_set("post_ver", target_version)
        state.status, state.pending_reload = "ready", true
        state.reload_auto = not manual and (ui.upd_mode and ui.upd_mode:Get() == 1)
        state.reload_at = state.reload_auto and (os.clock() + 1.5) or nil
        if state.card_open then state.card_mode = "ready" end
        ui.updater.refresh_ui()
        if Render and type(Render.CenteredNotification) == "function" then
            local key = state.reload_auto and not Engine.IsInGame() and "mc_upd_toast_ready" or "mc_upd_toast_ready_manual"
            Render.CenteredNotification(string.format(L(key), target_version), 5.0)
        end
    end, function()
        return state.request_id ~= request_id
    end)
end

function ui.updater.check(manual)
    local state = ui.updater.state
    local clock = os.clock()
    if state.status == "downloading" and clock - (state.busy_since or 0) <= 125 then return end
    if state.status == "checking" and clock - (state.busy_since or 0) <= 30 then return end
    local mode = ui.upd_mode and ui.upd_mode:Get() or 0
    if not manual and mode == 2 then return end
    state.request_id = state.request_id + 1
    local request_id = state.request_id
    state.status, state.busy_since = "checking", clock
    ui.updater.refresh_ui()
    local urls = {}
    for _, mirror in ipairs(K.UPD_MIRRORS) do
        urls[#urls + 1] = ui.updater.mirror_url(mirror, "main", "version.txt")
    end
    ui.updater.fetch(urls, 1, 6, function(body)
        return ui.updater.parse_version(body) ~= nil and not body:find("<")
    end, function(ok, body)
        if state.request_id ~= request_id then return end
        if not ok then
            state.status, state.error = "error", tostring(body or "version")
            ui.updater.refresh_ui()
            return
        end
        local remote_tuple = ui.updater.parse_version(body)
        local current_tuple = ui.updater.parse_version(K.VERSION)
        if not remote_tuple or not current_tuple then
            state.status = "error"
            ui.updater.refresh_ui()
            return
        end
        local remote_version = string.format("v%d.%d.%d", remote_tuple[1], remote_tuple[2], remote_tuple[3])
        if ui.updater.compare_versions(remote_tuple, current_tuple) <= 0 then
            state.status = state.pending_reload and "ready" or "idle"
            ui.updater.refresh_ui()
            if manual and not state.pending_reload and Render and type(Render.CenteredNotification) == "function" then
                Render.CenteredNotification(string.format(L("mc_upd_toast_latest"), K.VERSION), 4.0)
            end
            return
        end
        state.latest, state.status = remote_version, "available"
        local current_mode = ui.upd_mode and ui.upd_mode:Get() or 0
        if not manual and current_mode == 1 then
            ui.updater.install(remote_version, false)
            return
        end
        ui.updater.refresh_ui()
        ui.updater.fetch_changelog(remote_version, function(notes)
            if state.request_id ~= request_id then return end
            state.remote_notes = notes
            state.layout_cache = nil
            local skip_version = tostring(ui.updater.kv_get("skip_ver", "") or "")
            local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
            if manual or (not in_game and remote_version ~= skip_version and state.auto_shown ~= remote_version) then
                state.auto_shown = remote_version
                ui.updater.open_card("available")
            elseif state.notified ~= remote_version then
                state.notified = remote_version
                if Render and type(Render.CenteredNotification) == "function" then
                    Render.CenteredNotification(string.format(L("mc_upd_toast_avail"), remote_version), 6.0)
                end
            end
        end)
    end, function()
        return state.request_id ~= request_id
    end)
end

function ui.updater.show_changelog()
    local state = ui.updater.state
    if state.card_open then
        state.card_open = false
        ui.updater.stack_clear()
        return
    end
    state.current_notes = nil
    ui.updater.open_card("whatsnew")
    ui.updater.fetch_changelog(K.VERSION, function(notes)
        if state.card_open and state.card_mode == "whatsnew" then
            state.current_notes = notes
            state.layout_cache = nil
        end
    end)
end

function ui.updater.close_card()
    local state = ui.updater.state
    state.card_open, state.mouse_down, state.down_button = false, false, nil
    state.card_rect, state.buttons = nil, {}
    ui.updater.stack_clear()
end

function ui.updater.request_reload()
    local state = ui.updater.state
    if not state.pending_reload then return end
    if Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame() then
        state.reload_auto, state.reload_at = false, os.clock() + 1
        if Render and type(Render.CenteredNotification) == "function" then
            Render.CenteredNotification(string.format(L("mc_upd_toast_ready_manual"), tostring(state.latest or K.VERSION)), 5.0)
        end
        ui.updater.refresh_ui()
        return
    end
    state.reload_at, state.pending_reload = nil, false
    ui.updater.stack_clear()
    if Engine and type(Engine.ReloadScriptSystem) == "function" then Engine.ReloadScriptSystem() end
end

function ui.updater.tick()
    local state = ui.updater.state
    local clock = os.clock()
    if clock - (state.last_tick or 0) < 0.05 then return end
    state.last_tick = clock
    local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
    local mode = ui.upd_mode and ui.upd_mode:Get() or 0
    if not state.post_checked and not in_game then
        state.post_checked = true
        local installed_version = tostring(ui.updater.kv_get("post_ver", "") or "")
        if installed_version == K.VERSION then
            ui.updater.kv_set("post_ver", nil)
            state.latest = installed_version
            ui.updater.open_card("done")
        end
    end
    if state.pending_reload and state.reload_at and clock >= state.reload_at then
        if state.reload_auto and mode ~= 1 then
            state.reload_at = nil
        elseif not in_game then
            ui.updater.request_reload()
            return
        else
            state.reload_at = clock + 1
        end
    end
    if mode == 2 then return end
    if state.first_check then
        if clock - state.started_at < 2 then return end
        state.first_check, state.next_check = false, clock + K.UPD_CHECK_SEC
        ui.updater.check(false)
    elseif clock >= state.next_check then
        state.next_check = clock + K.UPD_CHECK_SEC
        ui.updater.check(false)
    end
end

function ui.updater.layout(font, width)
    local state = ui.updater.state
    local notes = ui.updater.notes()
    local language = localization.GetLanguage()
    local cached = state.layout_cache
    if cached and cached.notes == notes and cached.language == language and cached.width == width then
        return cached.lines
    end
    local lines = {}
    for i = 1, math.min(#notes, 5) do
        local current = ""
        for word in tostring(notes[i]):gmatch("%S+") do
            local candidate = current == "" and word or (current .. " " .. word)
            if current ~= "" and Render.TextSize(font, 12, candidate).x > width then
                lines[#lines + 1] = current
                current = word
                if #lines >= 5 then break end
            else
                current = candidate
            end
        end
        if #lines >= 5 then break end
        if current ~= "" then lines[#lines + 1] = current end
        if #lines >= 5 then break end
    end
    if #lines == 0 then lines[1] = L("mc_upd_card_fallback") end
    state.layout_cache = { notes = notes, language = language, width = width, lines = lines }
    return lines
end

function ui.updater.draw_button(id, x, y, width, height, label, primary)
    local state = ui.updater.state
    local hovered = Input.IsCursorInRect(x, y, width, height)
    state.buttons[#state.buttons + 1] = { id = id, x = x, y = y, w = width, h = height }
    local background = primary and Color(45, 136, 190, hovered and 248 or 224) or Color(255, 255, 255, hovered and 30 or 16)
    local border = primary and Color(95, 190, 240, 240) or Color(255, 255, 255, hovered and 66 or 34)
    Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), background, 5, Enum.DrawFlags.RoundCornersAll)
    Render.Rect(Vec2(x, y), Vec2(x + width, y + height), border, 5, Enum.DrawFlags.RoundCornersAll, 1)
    local extent = Render.TextSize(ui.updater.state.font_text, 12, label)
    Render.Text(ui.updater.state.font_text, 12, label, Vec2(x + (width - extent.x) / 2, y + (height - extent.y) / 2), Color(242, 246, 250, 255))
end

function ui.updater.draw()
    local state = ui.updater.state
    if not state.card_open then
        if state.card_rect then
            state.card_rect, state.buttons = nil, {}
            ui.updater.stack_clear()
        end
        return
    end
    if not Render or type(Render.ScreenSize) ~= "function" then return end
    if not state.font_title then
        state.font_title = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
            or Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
        state.font_text = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.MEDIUM)
            or state.font_title
    end
    if not state.font_title or not state.font_text then return end
    local screen = Render.ScreenSize()
    if not screen or screen.x < 280 or screen.y < 200 then return end
    local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
    if in_game and state.card_mode == "done" then
        ui.updater.close_card()
        return
    end
    local width, padding, header, footer = math.min(368, screen.x - 24), 14, 44, 30
    local lines = ui.updater.layout(state.font_text, width - padding * 2 - 8)
    local body_height = math.max(32, math.min(88, #lines * 16 + 4))
    local downloading = state.status == "downloading"
    local done = state.card_mode == "done"
    local ready = state.pending_reload or state.card_mode == "ready"
    local extra_height = (downloading or ready) and 24 or 0
    local height = padding + header + 9 + body_height + extra_height + 9 + footer + padding
    local clock = os.clock()
    local x, y = ui.updater.stack_position(width, height, screen, clock)
    local opening = math.max(0, math.min(1, (clock - (state.card_opened_at or clock)) / 0.18))
    local alpha = 1 - (1 - opening) ^ 3
    y = math.floor(y + (1 - alpha) * 8)
    state.card_rect, state.buttons = { x = x, y = y, w = width, h = height }, {}
    Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), Color(11, 15, 22, math.floor(244 * alpha)), 9, Enum.DrawFlags.RoundCornersAll)
    Render.Rect(Vec2(x, y), Vec2(x + width, y + height), Color(130, 165, 200, math.floor(82 * alpha)), 9, Enum.DrawFlags.RoundCornersAll, 1)
    local subtitle = "mc_upd_card_cur"
    if state.card_mode == "available" and not ready then
        subtitle = "mc_upd_card_avail"
    elseif ready or done then
        subtitle = "mc_upd_card_done"
    end
    Render.Text(state.font_title, 15, L("mc_upd_title"), Vec2(x + padding, y + padding), Color(242, 246, 250, math.floor(255 * alpha)))
    Render.Text(state.font_text, 12, L(subtitle), Vec2(x + padding, y + padding + 20), Color(104, 222, 248, math.floor(245 * alpha)))
    local version_text = K.VERSION
    if state.latest and (state.card_mode == "available" or downloading) then
        version_text = K.VERSION .. " -> " .. tostring(state.latest)
    elseif ready and state.latest then
        version_text = tostring(state.latest)
    elseif done then
        version_text = K.VERSION
    end
    local version_size = Render.TextSize(state.font_text, 11, version_text)
    Render.Text(state.font_text, 11, version_text, Vec2(x + width - padding - version_size.x - 28, y + padding + 4), Color(250, 210, 98, math.floor(245 * alpha)))
    local close_x, close_y = x + width - padding - 18, y + padding
    state.buttons[#state.buttons + 1] = { id = "close", x = close_x, y = close_y, w = 18, h = 18 }
    Render.FilledRect(Vec2(close_x, close_y), Vec2(close_x + 18, close_y + 18), Color(255, 255, 255, 20), 4, Enum.DrawFlags.RoundCornersAll)
    Render.Text(state.font_title, 12, "x", Vec2(close_x + 5, close_y + 1), Color(230, 234, 242, 255))
    local content_y = y + padding + header + 8
    for i, line in ipairs(lines) do
        Render.Text(state.font_text, 12, line, Vec2(x + padding + 2, content_y + (i - 1) * 16), Color(224, 228, 236, math.floor(245 * alpha)))
    end
    local footer_y = y + height - padding - footer
    if downloading then
        Render.Text(state.font_text, 11, L("mc_upd_card_downloading"), Vec2(x + padding, content_y + body_height + 3), Color(180, 186, 198, math.floor(240 * alpha)))
    elseif ready then
        Render.Text(state.font_text, 11, L("mc_upd_card_ready"), Vec2(x + padding, content_y + body_height + 3), Color(94, 224, 140, math.floor(245 * alpha)))
    end
    local inner = width - padding * 2
    if ready then
        local first = math.floor((inner - 6) * 0.62)
        ui.updater.draw_button("reload", x + padding, footer_y, first, footer, L("mc_upd_btn_reload"), true)
        ui.updater.draw_button("later", x + padding + first + 6, footer_y, inner - first - 6, footer, L("mc_upd_btn_later"), false)
    elseif state.card_mode == "available" then
        local gap = 5
        local third = math.floor((inner - gap * 2) * 0.28)
        local second = math.floor((inner - gap * 2) * 0.27)
        local first = inner - gap * 2 - third - second
        ui.updater.draw_button("update", x + padding, footer_y, first, footer, L("mc_upd_btn_update"), true)
        ui.updater.draw_button("later", x + padding + first + gap, footer_y, second, footer, L("mc_upd_btn_later"), false)
        ui.updater.draw_button("skip", x + padding + first + gap + second + gap, footer_y, third, footer, L("mc_upd_btn_skip"), false)
    elseif done then
        ui.updater.draw_button("ok", x + padding, footer_y, inner, footer, L("mc_upd_btn_ok"), false)
    else
        ui.updater.draw_button("ok", x + padding, footer_y, inner, footer, L("mc_upd_btn_ok"), false)
    end
end

function ui.updater.on_key(data)
    local state = ui.updater.state
    if not state.card_open or not data then return true end
    if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
        if not ui.updater.is_top_card() then return true end
        ui.updater.close_card()
        return false
    end
    if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
    local mouse_x, mouse_y = Input.GetCursorPos()
    if not mouse_x or not mouse_y then return true end
    local rect = state.card_rect
    local inside = rect and mouse_x >= rect.x and mouse_x <= rect.x + rect.w and mouse_y >= rect.y and mouse_y <= rect.y + rect.h
    if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
        if not inside then return true end
        state.mouse_down, state.down_button = true, nil
        for _, button in ipairs(state.buttons) do
            if mouse_x >= button.x and mouse_x <= button.x + button.w and mouse_y >= button.y and mouse_y <= button.y + button.h then
                state.down_button = button.id
                break
            end
        end
        return false
    end
    if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_UP or not state.mouse_down then return true end
    local pressed = state.down_button
    state.mouse_down, state.down_button = false, nil
    if not inside then return true end
    if pressed then
        for _, button in ipairs(state.buttons) do
            if button.id == pressed and mouse_x >= button.x and mouse_x <= button.x + button.w and mouse_y >= button.y and mouse_y <= button.y + button.h then
                if pressed == "close" or pressed == "later" or pressed == "ok" then
                    ui.updater.close_card()
                elseif pressed == "skip" then
                    if state.latest then ui.updater.kv_set("skip_ver", state.latest) end
                    ui.updater.close_card()
                elseif pressed == "update" and state.latest then
                    ui.updater.install(state.latest, true)
                elseif pressed == "reload" then
                    ui.updater.request_reload()
                end
                break
            end
        end
    end
    return false
end

function ui.updater.request_manual_check()
    ui.updater.check(true)
end

function ui.updater.request_reload_button()
    ui.updater.request_reload()
end

ui.updater.state.post_checked = false

local EMPTY = {}
function Utils.clear_list(list, keep)
    for i = #list, (keep or 0) + 1, -1 do
        list[i] = nil
    end
end

local function new_match()
    return {
        now = 0,
        player = nil,
        main = nil,
        units = {},
        by_id = {},
        sel = {},
        enemies = {},
        memory = {},
        next_world = -math.huge,
        next_map = -math.huge,
        next_farm = -math.huge,
        next_camp_scan = -math.huge,
        camps_at = -math.huge,
        camps = {},
        camp_intel = {},
        neutral_homes = {},
        own_towers = {},
        enemy_towers = {},
        waves = {},
        runes = {},
        records = {},
        carries = {},
        farm_assign = {},
        farm_cleared = {},
        ambushes = {},
        farm_disabled_camps = {},
        farm_empty_seen = {},
        camp_btns = {},
        camp_samples = {},
        tier_samples = {},
        stack_watch = {},
        stack_success = {},
        net_flights = {},
        net_delay = 0,
        net_delay_until = -math.huge,
        linken_pending = {},
        item_until = -math.huge,
        save_item_until = -math.huge,
        blink_retry = -math.huge,
        dodge_zones = {},
        hud = { imgs = {}, swallow = false },
    }
end
local S = new_match()
function Trace.report_status()
    Log.Write("[OpenAI Five] Order log enabled. " .. (Trace.status or "Waiting for qMCP registration."))
end
local function clear_hud(keep_camps)
    if S.hud.hidden_rows then Panel.restore_portraits() end
    S.hud.panel, S.hud.drag, S.hud.portraits, S.hud.swallow = nil, nil, nil, false
    if not keep_camps then Utils.clear_list(S.camp_btns) end
end
local performance = {
    enabled = false,
    hud = {},
    update = {},
    forecast = {},
    save = {},
    farm = {},
    world = {},
    dodger = {},
}

performance.details = {
    { performance.forecast, "mc_perf_forecast" },
    { performance.save, "mc_perf_save" },
    { performance.farm, "mc_perf_farm" },
    { performance.world, "mc_perf_world" },
    { performance.dodger, "mc_perf_dodger" },
}

function performance.reset_sample(sample)
    sample.total, sample.peak, sample.count = 0, 0, 0
    sample.next_report, sample.mean_ms, sample.peak_ms, sample.label = nil, nil, nil, nil
end

function performance.reset()
    performance.reset_sample(performance.hud)
    performance.reset_sample(performance.update)
    for _, item in ipairs(performance.details) do
        performance.reset_sample(item[1])
    end
end

function performance.record(sample, started, finished)
    local elapsed = finished - started
    if elapsed < 0 then return end
    sample.total = sample.total + elapsed
    sample.peak = math.max(sample.peak, elapsed)
    sample.count = sample.count + 1
    if not sample.next_report then sample.next_report = finished + K.PERF_REFRESH end
    if finished < sample.next_report then return end

    sample.mean_ms, sample.peak_ms = sample.total * 1000 / sample.count, sample.peak * 1000
    sample.total, sample.peak, sample.count = 0, 0, 0
    sample.next_report, sample.label = finished + K.PERF_REFRESH, nil
end

function performance.configure()
    performance.enabled = ui.perf_enable:Get()
    performance.clock, performance.approximate = nil, false
    performance.reset()
    if not performance.enabled then return end

    local chronos = package and package.loaded and package.loaded.chronos
    if
        not chronos
        and package
        and package.preload
        and type(package.preload.chronos) == "function"
        and type(require) == "function"
    then
        chronos = require("chronos")
    end
    if type(chronos) == "table" and type(chronos.nanotime) == "function" then
        performance.clock = chronos.nanotime
    elseif os and type(os.clock) == "function" then
        performance.clock, performance.approximate = os.clock, true
    end
end

do
    local item_opts = {}
    for _, name in ipairs(K.ITEMS) do
        item_opts[#item_opts + 1] = {
            name,
            "panorama/images/items/" .. name:gsub("^item_", "") .. "_png.vtex_c",
            name ~= "item_ethereal_blade",
        }
    end

    local hero_tab = UI.Create("Heroes", "Hero List", "Meepo")
    local hero_id = Engine.GetHeroIDByName("npc_dota_hero_meepo")
    if hero_id then hero_tab:LinkHero(hero_id, Enum.Attributes.DOTA_ATTRIBUTE_ALL) end
    hero_tab:Image(K.ICON_MEEPO)
    local p_main = hero_tab:Create("Main Settings")
    local p_save = hero_tab:Create("Save")
    local p_farm = hero_tab:Create("Farm")
    local p_keys = hero_tab:Create("Hotkeys")
    p_main:Image(K.ICON_MEEPO)
    p_save:Image(K.ICON_DIG)
    p_farm:Image(K.ICON_POOF)
    p_keys:Image(K.ICON_NET)

    local g_main = p_main:Create("mc_g_main", Enum.GroupSide.Left)
    local g_combo = p_main:Create("mc_g_combo", Enum.GroupSide.Left)
    local g_utils = p_main:Create("mc_g_utils", Enum.GroupSide.Left)
    local g_items = p_main:Create("mc_g_items", Enum.GroupSide.Right)
    local g_update = p_main:Create("mc_g_update", Enum.GroupSide.Right)
    local g_save = p_save:Create("mc_g_save", Enum.GroupSide.Left)
    local g_dodge = p_save:Create("mc_g_dodge", Enum.GroupSide.Right)
    local g_farm = p_farm:Create("mc_g_farm", Enum.GroupSide.Left)
    local g_hud_page = p_farm:Create("mc_g_hud", Enum.GroupSide.Right)
    local g_keys = p_keys:Create("mc_g_keys", Enum.GroupSide.Left)

    ui.enable = g_main:Switch("mc_enable", true, "\u{f011}")
    ui.enable:ToolTip("mc_enable_tip")
    ui.combo_key = g_main:Bind("mc_combo_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
    ui.combo_key:ToolTip("mc_combo_key_tip")
    ui.combo_spells = g_main:MultiSelect("mc_combo_spells", {
        { "net", K.ICON_NET, true },
        { "poof", K.ICON_POOF, true },
    }, true)
    ui.combo_spells:Icon("\u{f0d0}")
    ui.combo_spells:DragAllowed(false)
    ui.combo_opts = g_main:Label("mc_combo_opts", "\u{f1de}")

    ui.upd_mode = g_update:Combo("mc_upd_mode", { "mc_upd_m_ask", "mc_upd_m_auto", "mc_upd_m_off" }, 0)
    ui.upd_mode:Icon("\u{f021}")
    ui.upd_mode:ToolTip("mc_upd_mode_tip")
    ui.upd_status = g_update:Label("mc_upd_status_lbl", "\u{f05a}")
    ui.upd_check = g_update:Button("mc_upd_check", ui.updater.request_manual_check)
    ui.upd_check:Icon("\u{f019}")
    ui.upd_check:ToolTip("mc_upd_check_tip")
    ui.upd_changelog = g_update:Button("mc_upd_changelog", ui.updater.show_changelog)
    ui.upd_changelog:Icon("\u{f15c}")
    ui.upd_changelog:ToolTip("mc_upd_changelog_tip")
    ui.upd_reload = g_update:Button("mc_upd_reload", ui.updater.request_reload_button)
    ui.upd_reload:Icon("\u{f2f1}")
    ui.upd_reload:ToolTip("mc_upd_reload_tip")
    ui.upd_reload:Visible(false)
    ui.upd_mode:SetCallback(ui.updater.refresh_ui)
    ui.updater.refresh_ui()

    ui.poof_gather = g_keys:Bind("mc_poof_gather", Enum.ButtonCode.KEY_NONE, "\u{f245}")
    ui.poof_gather:ToolTip("mc_poof_gather_tip")
    ui.poof_self = g_keys:Bind("mc_poof_self", Enum.ButtonCode.KEY_NONE, "\u{f192}")
    ui.poof_self:ToolTip("mc_poof_self_tip")
    ui.poof_cursor = g_keys:Bind("mc_poof_cursor", Enum.ButtonCode.KEY_NONE, "\u{f05b}")
    ui.poof_cursor:ToolTip("mc_poof_cursor_tip")
    ui.net_cursor = g_keys:Bind("mc_net_cursor", Enum.ButtonCode.KEY_NONE, "\u{f140}")
    ui.net_cursor:ToolTip("mc_net_cursor_tip")
    ui.net_spread = g_keys:Bind("mc_net_spread", Enum.ButtonCode.KEY_NONE, "\u{f0c8}")
    ui.net_spread:ToolTip("mc_net_spread_tip")
    ui.pick_low = g_keys:Bind("mc_pick_low", Enum.ButtonCode.KEY_NONE, "\u{f004}")
    ui.pick_low:ToolTip("mc_pick_low_tip")
    ui.gather_weak = g_keys:Bind("mc_gather_weak", Enum.ButtonCode.KEY_NONE, "\u{f0c0}")
    ui.gather_weak:ToolTip("mc_gather_weak_tip")
    ui.gather_anchor = g_keys:Bind("mc_gather_anchor", Enum.ButtonCode.KEY_NONE, "\u{f015}")
    ui.gather_anchor:ToolTip("mc_gather_anchor_tip")
    ui.cancel_poofs = g_keys:Bind("mc_cancel_poofs", Enum.ButtonCode.KEY_NONE, "\u{f05e}")
    ui.cancel_poofs:ToolTip("mc_cancel_poofs_tip")
    ui.select_free = g_keys:Bind("mc_select_free", Enum.ButtonCode.KEY_NONE, "\u{f0c0}")
    ui.select_free:ToolTip("mc_select_free_tip")
    ui.all_home = g_keys:Bind("mc_all_home", Enum.ButtonCode.KEY_NONE, "\u{f015}")
    ui.all_home:ToolTip("mc_all_home_tip")
    ui.poof_gather:Image(K.ICON_POOF)
    ui.poof_self:Image(K.ICON_POOF)
    ui.poof_cursor:Image(K.ICON_POOF)
    ui.net_cursor:Image(K.ICON_NET)
    ui.net_spread:Image(K.ICON_NET)
    ui.gather_weak:Image(K.ICON_POOF)
    ui.gather_anchor:Image(K.ICON_POOF)
    ui.cancel_poofs:Image(K.ICON_POOF)
    ui.all_home:Image(K.ICON_TP)
    ui.pick_low:Icon("\u{f004}")
    ui.select_free:Image(K.ICON_GROUP)

    ui.dota_meepo = g_utils:Switch("mc_dota_meepo", true, "\u{f013}")
    ui.dota_meepo:ToolTip("mc_dota_meepo_tip")
    ui.items = g_items:MultiSelect("mc_items_use", item_opts, false)
    ui.items:Icon("\u{f290}")
    ui.items:DragAllowed(false)
    local linken_opts = {}
    for _, name in ipairs(K.LINKEN_BREAKERS) do
        linken_opts[#linken_opts + 1] =
            { name, "panorama/images/items/" .. name:gsub("^item_", "") .. "_png.vtex_c", true }
    end
    ui.linkens = g_items:MultiSelect("mc_linkens", linken_opts, false)
    ui.linkens:Icon("\u{f05e}")
    ui.linkens:DragAllowed(true)
    ui.linkens:ToolTip("mc_linkens_tip")
    ui.save_tools = g_items:MultiSelect("mc_save_tools", {
        { "disperser", "panorama/images/items/disperser_png.vtex_c", true },
        { "eblade", "panorama/images/items/ethereal_blade_png.vtex_c", true },
        { "pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
        { "net", K.ICON_NET, true },
        { "fling", K.ICON_MEEPO, true },
    }, true)
    ui.save_tools:Icon("\u{f0fa}")
    ui.save_tools:DragAllowed(false)
    ui.save_tools:ToolTip("mc_save_tools_tip")
    ui.cast_guard = g_combo:Switch("mc_cast_guard", true, "\u{f05e}")
    ui.cast_guard:ToolTip("mc_cast_guard_tip")
    local g_guard = ui.cast_guard:Gear("mc_cast_guard_gear")
    ui.cast_guard_manual = g_guard:Switch("mc_cast_guard_manual", false, "\u{f05e}")
    ui.cast_guard_manual:ToolTip("mc_cast_guard_manual_tip")
    ui.preblink = g_combo:Switch("mc_preblink", true, "\u{f0e7}")
    ui.preblink:Image(K.ICON_BLINK)
    ui.preblink:ToolTip("mc_preblink_tip")
    ui.manual_seconds = g_combo:Slider("mc_manual_seconds", 0, 15, 6)
    ui.manual_seconds:ToolTip("mc_manual_tip")
    ui.synergy = g_combo:Switch("mc_synergy", true, "\u{f0e8}")
    ui.synergy:ToolTip("mc_synergy_tip")
    local g_synergy = ui.synergy:Gear("mc_synergy")
    ui.cb_sync = g_synergy:Switch("mc_cb_sync", true)
    ui.cb_sync:ToolTip("mc_cb_tip")
    ui.order_trace = g_synergy:Switch("mc_order_trace", false, "\u{f0cb}")
    ui.order_trace:ToolTip("mc_order_trace_tip")
    ui.order_trace:SetCallback(function()
        S.order_trace = {}
        for _, r in pairs(S.records) do
            r.trace_signature = nil
        end
        if ui.order_trace:Get() then Trace.report_status() end
    end)
    ui.rescue_trace = g_synergy:Switch("mc_rescue_trace", false, "\u{f188}")
    ui.rescue_trace:ToolTip("mc_rescue_trace_tip")
    ui.rescue_trace:SetCallback(function()
        S.rescue_trace, S.wg_audit, S.wg_audit_config, S.wg_observe_at = nil, nil, nil, nil
    end)
    ui.net_tp = g_combo:Switch("mc_net_tp", true, "\u{f140}")
    ui.net_tp:Image(K.ICON_NET)
    ui.net_tp:ToolTip("mc_net_tp_tip")
    ui.net_channel = g_combo:Switch("mc_net_channel", true, "\u{f140}")
    ui.net_channel:Image(K.ICON_NET)
    ui.net_channel:ToolTip("mc_net_channel_tip")
    ui.anti_init = g_combo:Switch("mc_anti_init", true, "\u{f0e7}")
    ui.anti_init:ToolTip("mc_anti_init_tip")
    ui.hit_run = g_combo:Switch("mc_hit_run", true, "\u{f70c}")
    ui.hit_run:ToolTip("mc_hit_run_tip")
    ui.safe_combo = g_combo:Switch("mc_safe_combo", true)
    ui.safe_combo:ToolTip("mc_safe_combo_tip")
    ui.safe_chase = g_combo:Switch("mc_safe_chase", true)
    ui.safe_chase:ToolTip("mc_safe_chase_tip")
    ui.combo_bkb = g_combo:Switch("mc_combo_bkb", true, "\u{f132}")
    ui.combo_bkb:Image(K.ICON_BKB)
    ui.combo_bkb:ToolTip("mc_combo_bkb_tip")
    ui.combo_mana_warn = g_combo:Switch("mc_combo_mana_warn", true, "\u{f071}")
    ui.combo_mana_warn:ToolTip("mc_combo_mana_warn_tip")
    local g_co = ui.combo_opts:Gear("mc_combo_opts_gear")
    ui.combo_who = g_co:Combo("mc_combo_who", { "mc_who_all", "mc_who_sel", "mc_who_nearby" }, 0)
    ui.combo_who:Icon("\u{f0c0}")
    ui.combo_fov = g_co:Slider("mc_combo_fov", 60, 500, 180, "%d px")
    ui.combo_fov:Icon("\u{f05b}")
    ui.combo_fov:ToolTip("mc_combo_fov_tip")
    ui.fog_time = g_co:Slider("mc_fog_time", 200, 2000, 900, "%d ms")
    ui.fog_time:Icon("\u{f06e}")
    ui.fog_time:ToolTip("mc_fog_time_tip")
    ui.combo_bkb_enemies = g_co:Slider("mc_combo_bkb_enemies", 1, 5, 2, "%d")
    ui.combo_bkb_enemies:Icon("\u{f0c0}")
    ui.combo_bkb_enemies:ToolTip("mc_combo_bkb_enemies")
    ui.combo_bkb_hp = g_co:Slider("mc_combo_bkb_hp", 15, 80, 45, "%d%%")
    ui.combo_bkb_hp:Icon("\u{f004}")
    ui.combo_bkb_hp:ToolTip("mc_combo_bkb_hp")
    ui.combo_bm = g_co:Switch("mc_combo_bm", true, "\u{f3ed}")
    ui.combo_bm:ToolTip("mc_combo_bm_tip")
    ui.combo_poof_dps = g_co:Switch("mc_combo_poof_dps", true, "\u{f0e7}")
    ui.combo_poof_dps:ToolTip("mc_combo_poof_dps_tip")
    ui.combo_fling = g_co:Switch("mc_combo_fling", true, "\u{f064}")
    ui.combo_fling:ToolTip("mc_combo_fling_tip")
    ui.combo_main_join = g_co:Switch("mc_combo_main_join", false, "\u{f2f1}")
    ui.combo_main_join:ToolTip("mc_combo_main_join_tip")
    ui.combo_bodyblock = g_co:Switch("mc_combo_bodyblock", true, "\u{f256}")
    ui.combo_bodyblock:ToolTip("mc_combo_bodyblock_tip")
    ui.preblink_max = g_co:Slider("mc_preblink_max", 1, 5, 5, "%d")
    ui.preblink_max:Icon("\u{f0c0}")
    ui.preblink_max:ToolTip("mc_preblink_max_tip")

    ui.smart = g_save:Switch("mc_smart", true, "\u{f004}")
    ui.smart:ToolTip("mc_smart_tip")
    local forecast = ui.smart:Gear("mc_smart_opts")
    ui.horizon = forecast:Slider("mc_horizon", 500, 2000, 1500, "%d ms")
    ui.horizon:Icon("\u{f017}")
    ui.incoming = forecast:Switch("mc_incoming", true, "\u{f071}")

    ui.save_dig = g_save:Switch("mc_save_dig", true, "\u{f3ed}")
    ui.save_dig:Image(K.ICON_DIG)
    local g_dig = ui.save_dig:Gear("mc_save_dig_gear")
    ui.save_dig_hp = g_dig:Slider("mc_save_dig_hp", 10, 65, 30, "%d%%")
    ui.save_dig_hp:Icon("\u{f004}")

    ui.save_shard = g_save:Switch("mc_save_shard", true, "\u{f0c0}")
    ui.save_shard:Image(K.ICON_SHARD)
    ui.save_shard:ToolTip("mc_save_shard_tip")
    local g_shard = ui.save_shard:Gear("mc_save_shard_gear")
    ui.save_shard_hp = g_shard:Slider("mc_save_shard_hp", 10, 65, 36, "%d%%")
    ui.save_shard_hp:Icon("\u{f004}")

    ui.save_poof = g_save:Switch("mc_save_poof", true, "\u{f70c}")
    ui.save_poof:Image(K.ICON_POOF)
    ui.save_poof:ToolTip("mc_save_poof_tip")
    ui.save_one = g_save:Switch("mc_save_one", true, "\u{f1b0}")
    ui.save_one:ToolTip("mc_save_one_tip")
    local g_sp = ui.save_poof:Gear("mc_save_poof_gear")
    ui.save_poof_hp = g_sp:Slider("mc_save_poof_hp", 10, 60, 28, "%d%%")
    ui.save_poof_hp:Icon("\u{f004}")
    ui.save_who = g_sp:Combo("mc_save_who", { "mc_save_who_all", "mc_save_who_clones", "mc_save_who_main" }, 0)
    ui.save_who:Icon("\u{f007}")

    ui.save_tp = g_save:Switch("mc_save_tp", true, "\u{f015}")
    ui.save_tp:Image(K.ICON_TP)
    ui.save_tp:ToolTip("mc_save_tp_tip")
    ui.save_bkb = g_save:Switch("mc_save_bkb", true, "\u{f132}")
    ui.save_bkb:Image(K.ICON_BKB)
    ui.save_bkb:ToolTip("mc_save_bkb_tip")
    ui.anchor = g_save:Switch("mc_anchor", false, "\u{f13d}")
    ui.anchor:Image(K.ICON_ANCHOR)
    ui.anchor:ToolTip("mc_anchor_tip")
    ui.save_dodge = g_dodge:Switch("mc_save_dodge", true, "\u{f0b2}")
    ui.save_dodge:ToolTip("mc_save_dodge_tip")
    ui.dodger = g_dodge:Switch("mc_dodger", true, "\u{f3ed}")
    ui.dodger:ToolTip("mc_dodger_tip")
    local g_dodger = ui.dodger:Gear("mc_dodger_options")
    ui.dx_share = g_dodger:Switch("mc_dx_share", true, "\u{f0c1}")
    ui.dx_share:ToolTip("mc_dx_share_tip")
    ui.dx_neutral = g_dodger:Switch("mc_dx_neutral", true, "\u{f54b}")
    ui.dx_neutral:ToolTip("mc_dx_neutral_tip")
    ui.dodger_blink = g_dodger:Switch("mc_dodger_blink", true, "\u{f0e7}")
    ui.dodger_blink:ToolTip("mc_dodger_blink_tip")
    ui.dx_rules = g_dodger:MultiSelect("mc_dx_rules", DodgeStats.rules, false)
    ui.dx_rules:DragAllowed(false)
    ui.dx_rules:Icon("\u{f0ae}")
    ui.dx_rules:ToolTip("mc_dx_tip_rules")
    ui.dx_main = g_dodger:Slider("mc_dx_main", 0, 150, 0, "%d ms")
    ui.dx_clones = g_dodger:Slider("mc_dx_clones", 0, 150, 0, "%d ms")
    for _, w in ipairs({ ui.dx_main, ui.dx_clones }) do
        w:Icon("\u{f017}")
        w:ToolTip("mc_dx_tip_time")
    end
    ui.dx_zones = g_dodger:Switch("mc_dx_zones", true, "\u{f140}")
    ui.dx = g_dodger:Switch("mc_dx", false, "\u{f201}")
    ui.dx:ToolTip("mc_dx_tip")
    local dx = ui.dx:Gear("mc_dx_options")
    ui.dx_panel = dx:Switch("mc_dx_panel", true, "\u{f03a}")
    ui.dx_dump = dx:Button("mc_dx_dump", function() DodgeStats.report() end)
    ui.dx_clear = dx:Button("mc_dx_clear", function() DodgeStats.reset() end)
    ui.dx_dump:Icon("\u{f0c7}")
    ui.dx_clear:Icon("\u{f2ed}")

    ui.wg = g_dodge:Switch("mc_wg", true, "\u{f1b3}")
    ui.wg:ToolTip("mc_wg_tip")
    local wg = ui.wg:Gear("mc_wg_opts")
    ui.wg_prediction = wg:Switch("mc_wg_prediction", true, "\u{f201}")
    ui.wg_prediction:ToolTip("mc_wg_prediction_tip")
    ui.wg_dig = wg:Switch("mc_wg_dig", false, "\u{f3ed}")
    ui.wg_dig:ToolTip("mc_wg_dig_tip")
    ui.wg_report = wg:Button("mc_wg_report", function() Windguild.report() end)
    ui.wg_report:Icon("\u{f0c7}")

    ui.farm_enable = g_farm:Switch("mc_farm_enable", true, "\u{f1bb}")
    ui.farm_enable:Image(K.ICON_FARM)
    ui.farm_enable:ToolTip("mc_farm_enable_tip")
    local g_fm = ui.farm_enable:Gear("mc_farm_gear")
    ui.smart_farm = g_fm:Switch("mc_smart_farm", true, "\u{f201}")
    ui.smart_farm:ToolTip("mc_sf_tip")
    ui.farm_gold_early = g_fm:Slider("mc_farm_gold_early", 0, 200, 100, "%d%%")
    ui.farm_xp_early = g_fm:Slider("mc_farm_xp_early", 0, 200, 120, "%d%%")
    ui.farm_gold_late = g_fm:Slider("mc_farm_gold_late", 0, 200, 100, "%d%%")
    ui.farm_xp_late = g_fm:Slider("mc_farm_xp_late", 0, 200, 80, "%d%%")
    ui.risk_weight = g_fm:Slider("mc_risk_weight", 0, 100, 65, "%d%%")
    ui.risk_weight:Icon("\u{f071}")
    ui.sf_hp = g_fm:Slider("mc_sf_hp", 15, 60, 30, "%d%%")
    ui.sf_hp:Icon("\u{f004}")
    ui.risk_map = g_fm:Switch("mc_risk_map", true, "\u{f279}")
    ui.risk_map:ToolTip("mc_risk_hint")
    ui.farm_est = g_fm:Switch("mc_farm_est", true, "\u{f155}")
    ui.farm_who = g_fm:Combo("mc_farm_who", { "mc_farm_clones", "mc_farm_unsel", "mc_farm_all" }, 0)
    ui.farm_who:Icon("\u{f0c0}")
    ui.farm_poof = g_fm:Switch("mc_farm_poof", true, "\u{f1e2}")
    ui.farm_rescue = g_fm:Switch("mc_farm_rescue", true, "\u{f3ed}")
    ui.farm_rescue:ToolTip("mc_farm_rescue_tip")
    ui.farm_travel = g_fm:Switch("mc_farm_travel", false, "\u{f70c}")
    ui.farm_travel:ToolTip("mc_farm_travel_tip")
    ui.farm_guard = g_fm:Switch("mc_farm_guard", true, "\u{f043}")
    ui.farm_avoid = g_fm:Slider("mc_farm_avoid", 0, 45, 18)
    ui.farm_avoid:ToolTip("mc_farm_avoid_tip")
    ui.farm_guard:ToolTip("mc_farm_guard_tip")
    ui.farm_gank = g_fm:Switch("mc_farm_gank", true, "\u{f071}")
    ui.farm_gank:ToolTip("mc_farm_gank_tip")
    ui.farm_gank_radius = g_fm:Slider("mc_farm_gank_radius", 1000, 3500, 2000, "%d")
    ui.farm_gank_mid = g_fm:Slider("mc_farm_gank_mid", 2, 5, 2, "%d")
    ui.farm_gank_mid:ToolTip("mc_farm_gank_mid_tip")
    ui.farm_gank_count = g_fm:Slider("mc_farm_gank_count", 2, 5, 3, "%d")
    ui.farm_gank_window = g_fm:Slider("mc_farm_gank_window", 1, 6, 3, "%d")
    ui.farm_mana = g_fm:Slider("mc_farm_mana", 0, 80, 25, "%d%%")
    ui.farm_mana:Icon("\u{f043}")
    ui.farm_mana:ToolTip("mc_farm_mana_tip")
    ui.farm_keep_poofs = g_fm:Slider("mc_farm_keep_poofs", 0, 3, 1, "%d")
    ui.farm_keep_poofs:Icon("\u{f0e7}")
    ui.farm_keep_poofs:ToolTip("mc_farm_keep_poofs_tip")
    ui.farm_poof_out = g_fm:Switch("mc_farm_poof_out", true, "\u{f70c}")
    ui.farm_poof_out:ToolTip("mc_farm_poof_out_tip")
    ui.farm_stack = g_fm:Switch("mc_farm_stack", true, "\u{f017}")
    ui.farm_stack:ToolTip("mc_farm_stack_tip")
    ui.farm_ancients = g_fm:Switch("mc_farm_ancients", true, "\u{f6d5}")
    ui.farm_ancients:ToolTip("mc_farm_ancients_tip")
    ui.farm_enemy_jg = g_fm:Switch("mc_farm_enemy_jg", true, "\u{f54c}")
    ui.farm_enemy_jg:ToolTip("mc_farm_enemy_jg_tip")
    ui.farm_runes = g_fm:Switch("mc_farm_runes", true, "\u{f3a5}")
    ui.farm_runes:ToolTip("mc_farm_runes_tip")
    ui.farm_markers = g_fm:Switch("mc_farm_markers", true, "\u{f3c5}")
    ui.farm_markers:ToolTip("mc_farm_markers_tip")

    ui.farm_restore = g_fm:Button("mc_farm_restore", function()
        S.farm_disabled_camps = {}
        S.next_farm = -math.huge
    end)
    ui.farm_restore:Icon("\u{f2ea}")
    ui.farm_restore:ToolTip("mc_farm_restore_tip")

    ui.farm_key = g_farm:Bind("mc_farm_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
    ui.farm_key:ToolTip("mc_farm_key_tip")
    ui.farm_waves = g_farm:Switch("mc_farm_waves", true, "\u{f101}")
    ui.farm_wave_hp = g_fm:Slider("mc_farm_wave_hp", 30, 80, 60, "%d%%")
    ui.farm_wave_hp:Icon("\u{f004}")
    ui.farm_wave_hp:ToolTip("mc_farm_wave_hp_tip")
    ui.farm_waves:ToolTip("mc_farm_waves_tip")

    ui.hud_enable = g_hud_page:Switch("mc_hud_enable", true, "\u{f2d0}")
    ui.hud_enable:ToolTip("mc_hud_enable_tip")
    local g_hud = ui.hud_enable:Gear("mc_hud_gear")
    ui.net_stats = g_hud:Switch("mc_net_stats", true)
    ui.net_stats:ToolTip("mc_net_stats_tip")
    ui.hud_layout = g_hud:Combo("mc_hud_layout", K.HUD_LAYOUTS, K.HUD_DOTA)
    ui.hud_layout:Icon("\u{f0db}")
    ui.hud_layout:ToolTip("mc_hud_layout_tip")
    ui.pro_labels = g_hud:Switch("mc_pro_labels", false, "\u{f02b}")
    ui.pro_labels:ToolTip("mc_pro_labels_tip")
    ui.pro_x = g_hud:Slider("mc_pro_x", 0, 7680, 0, "%d px")
    ui.pro_x:Icon("\u{f337}")
    ui.pro_y = g_hud:Slider("mc_pro_y", 0, 4320, 0, "%d px")
    ui.pro_y:Icon("\u{f338}")
    ui.pro_reset = g_hud:Button("mc_pro_reset", function()
        S.hud.drag = nil
        ui.pro_x:Set(0)
        ui.pro_y:Set(0)
    end)
    ui.pro_reset:Icon("\u{f2ea}")
    ui.hud_dock = g_hud:Switch("mc_hud_dock", true, "\u{f279}")
    ui.hud_dock:ToolTip("mc_hud_dock_tip")
    ui.capture = g_hud:Switch("mc_capture", false, "\u{f03d}")
    ui.capture:ToolTip("mc_capture_tip")
    ui.hud_alt = g_hud:Switch("mc_hud_alt", false, "\u{f245}")
    ui.hud_alt:ToolTip("mc_hud_alt_tip")
    ui.hud_ctrl = g_hud:Switch("mc_hud_ctrl", false, "\u{f11c}")
    ui.hud_ctrl:ToolTip("mc_hud_ctrl_tip")
    ui.hide_menu = g_hud:Switch("mc_hide_menu", true, "\u{f070}")
    ui.hide_menu:ToolTip("mc_hide_menu_tip")
    ui.target_ring = g_hud:Switch("mc_target_ring", true, "\u{f05b}")
    ui.target_ring:ToolTip("mc_target_ring_tip")
    ui.hud_tips = g_hud:Switch("mc_hud_tips", true, "\u{f05a}")
    ui.hud_tips:ToolTip("mc_hud_tips_tip")
    ui.hud_scale = g_hud:Slider("mc_hud_scale", 70, 160, 100, "%d%%")
    ui.hud_scale:Icon("\u{f065}")
    ui.hud_x = g_hud:Slider("mc_hud_x", 0, 7680, 760, "%d px")
    ui.hud_x:Icon("\u{f337}")
    ui.hud_y = g_hud:Slider("mc_hud_y", 0, 4320, 865, "%d px")
    ui.hud_y:Icon("\u{f338}")

    ui.hud_head_nums = g_hud:Switch("mc_hud_head_nums", true, "\u{f292}")
    ui.hud_head_nums:ToolTip("mc_hud_head_nums_tip")
    ui.hud_head_poof = g_hud:Switch("mc_hud_head_poof", true, "\u{f0e7}")
    ui.hud_head_poof:ToolTip("mc_hud_head_poof_tip")
    ui.perf_enable = g_hud_page:Switch("mc_perf_enable", false, "\u{f080}")
    ui.perf_enable:ToolTip("mc_perf_tip")

    local bind_language
    function Controls.refresh_bind_names()
        local language = localization.GetLanguage()
        if language == bind_language then return end
        bind_language = language
        ui.pick_low:Properties(L("mc_bind_low"))
        ui.combo_key:Properties(L("mc_bind_combo"))
        ui.poof_gather:Properties(L("mc_bind_gather"))
        ui.poof_self:Properties(L("mc_bind_self"))
        ui.farm_key:Properties(L("mc_bind_farm"))
        ui.poof_cursor:Properties(L("mc_bind_poof_cur"))
        ui.net_cursor:Properties(L("mc_bind_net_cur"))
    end
    Controls.refresh_bind_names()

    local main_widgets = {
        ui.gather_weak,
        ui.gather_anchor,
        ui.cancel_poofs,
        ui.select_free,
        ui.all_home,
        ui.net_spread,
        ui.save_one,
        ui.poof_gather,
        ui.poof_self,
        ui.poof_cursor,
        ui.net_cursor,
        ui.combo_key,
        ui.combo_spells,
        ui.items,
        ui.linkens,
        ui.cast_guard,
        ui.preblink,
        ui.manual_seconds,
        ui.synergy,
        ui.net_tp,
        ui.net_channel,
        ui.anti_init,
        ui.hit_run,
        ui.combo_bkb,
        ui.combo_mana_warn,
        ui.combo_opts,
        ui.combo_who,
        ui.combo_fov,
        ui.fog_time,
        ui.combo_bkb_enemies,
        ui.combo_bkb_hp,
        ui.combo_bm,
        ui.combo_poof_dps,
        ui.combo_fling,
        ui.combo_main_join,
        ui.combo_bodyblock,
        ui.safe_combo,
        ui.safe_chase,
        ui.preblink_max,
        ui.save_dig,
        ui.save_shard,
        ui.save_poof,
        ui.save_tp,
        ui.save_bkb,
        ui.anchor,
        ui.save_tools,
        ui.save_dodge,
        ui.dodger,
        ui.farm_enable,
        ui.farm_key,
        ui.hud_enable,
        ui.hud_ctrl,
        ui.hide_menu,
        ui.target_ring,
        ui.hud_head_nums,
        ui.hud_head_poof,
        ui.dota_meepo,
        ui.perf_enable,
        ui.pick_low,
        ui.order_trace,
        ui.rescue_trace,
    }

    function Controls.sync_menu()
        local on = ui.enable:Get()
        for _, w in ipairs(main_widgets) do
            w:Disabled(not on)
        end
        ui.cb_sync:Disabled(not on or not ui.synergy:Get())
        ui.cast_guard_manual:Disabled(not on or not ui.cast_guard:Get())
        ui.save_dig_hp:Disabled(not on or not ui.save_dig:Get())
        ui.save_shard_hp:Disabled(not on or not ui.save_shard:Get())
        local save_poof = ui.save_poof:Get()
        ui.save_poof_hp:Disabled(not on or not (save_poof or ui.save_tp:Get()))
        ui.save_who:Disabled(not on or not save_poof)
        ui.dodger_blink:Disabled(not on or not ui.dodger:Get())
        local dodge = on and ui.dodger:Get()
        ui.dx_rules:Disabled(not dodge)
        ui.dx_main:Disabled(not dodge)
        ui.dx_clones:Disabled(not dodge)
        ui.dx_zones:Disabled(not dodge)
        ui.dx:Disabled(not on)
        ui.wg:Disabled(not on)
        local predict = on and ui.wg:Get() and ui.smart:Get()
        ui.wg_prediction:Disabled(not predict)
        ui.wg_dig:Disabled(not predict or not ui.wg_prediction:Get() or not ui.save_dig:Get())
        ui.dx_panel:Disabled(not on or not ui.dx:Get())
        ui.dx_dump:Disabled(not on or not ui.dx:Get())
        ui.dx_clear:Disabled(not on or not ui.dx:Get())
        ui.wg_report:Disabled(not on or not ui.wg:Get())
        local fm = on and ui.farm_enable:Get()
        ui.smart:Disabled(not on)
        ui.horizon:Disabled(not on or not ui.smart:Get())
        ui.incoming:Disabled(not on or not ui.smart:Get())
        ui.smart_farm:Disabled(not fm)
        local sf = fm and ui.smart_farm:Get()
        ui.farm_gold_early:Disabled(not sf)
        ui.farm_xp_early:Disabled(not sf)
        ui.farm_gold_late:Disabled(not sf)
        ui.farm_xp_late:Disabled(not sf)
        ui.risk_weight:Disabled(not sf)
        ui.risk_map:Disabled(not sf or not ui.farm_markers:Get())
        ui.sf_hp:Disabled(not sf)
        ui.farm_est:Disabled(not sf)
        ui.farm_waves:Disabled(not fm)
        ui.farm_wave_hp:Disabled(not fm or not ui.farm_waves:Get())
        ui.farm_who:Disabled(not fm)
        ui.farm_gank:Disabled(not fm)
        ui.farm_gank_radius:Disabled(not fm or not ui.farm_gank:Get())
        ui.farm_gank_mid:Disabled(not fm or not ui.farm_gank:Get())
        ui.farm_gank_count:Disabled(not fm or not ui.farm_gank:Get())
        ui.farm_gank_window:Disabled(not fm or not ui.farm_gank:Get())
        ui.farm_avoid:Disabled(not fm)
        ui.farm_guard:Disabled(not fm)
        ui.farm_poof:Disabled(not fm)
        ui.farm_rescue:Disabled(not fm)
        ui.farm_travel:Disabled(not fm)
        local farm_cast = fm and (ui.farm_poof:Get() or ui.farm_travel:Get())
        ui.farm_mana:Disabled(not farm_cast)
        ui.farm_keep_poofs:Disabled(not farm_cast)
        ui.farm_restore:Disabled(not fm)
        ui.farm_poof_out:Disabled(not fm or not ui.farm_travel:Get())
        ui.farm_stack:Disabled(not fm)
        ui.farm_ancients:Disabled(not fm)
        ui.farm_enemy_jg:Disabled(not fm)
        ui.farm_runes:Disabled(not fm)
        ui.farm_markers:Disabled(not fm)
        local hud_on = on and ui.hud_enable:Get()
        ui.net_stats:Disabled(not hud_on)
        local hud_mode = ui.hud_layout:Get()
        local docked = hud_mode == K.HUD_VERTICAL and ui.hud_dock:Get()
        local portraits = hud_mode == K.HUD_DOTA
        ui.hud_layout:Disabled(not hud_on)
        ui.hud_dock:Disabled(not hud_on or hud_mode ~= K.HUD_VERTICAL)
        ui.capture:Disabled(not hud_on)
        ui.hud_alt:Disabled(not on)
        ui.hud_tips:Disabled(not hud_on)
        ui.hud_scale:Disabled(not hud_on)
        local pro = hud_mode == K.HUD_PRO
        ui.hud_dock:Visible(hud_mode == K.HUD_VERTICAL)
        ui.hud_x:Visible(not docked and not pro and not portraits)
        ui.hud_y:Visible(not docked and not pro and not portraits)
        ui.pro_labels:Visible(pro)
        ui.pro_x:Visible(pro)
        ui.pro_y:Visible(pro)
        ui.pro_reset:Visible(pro)
        ui.hud_head_poof:Visible(ui.hud_head_nums:Get())
        ui.hud_x:Disabled(not hud_on or docked or pro or portraits)
        ui.hud_y:Disabled(not hud_on or docked or pro or portraits)
        ui.pro_labels:Disabled(not hud_on or not pro)
        ui.pro_x:Disabled(not hud_on or not pro)
        ui.pro_y:Disabled(not hud_on or not pro)
        ui.pro_reset:Disabled(not hud_on or not pro)
        ui.hud_head_poof:Disabled(not on or not ui.hud_head_nums:Get())
        if not hud_on then clear_hud() end
    end
    ui.enable:SetCallback(function()
        Controls.sync_menu()
        performance.reset()
    end, true)
    ui.farm_travel:SetCallback(Controls.sync_menu)
    ui.farm_poof_out:SetCallback(Controls.sync_menu)
    ui.save_dig:SetCallback(Controls.sync_menu)
    ui.save_shard:SetCallback(Controls.sync_menu)
    local function refresh_anchor()
        S.next_world = -math.huge
        if not ui.save_poof:Get() or not ui.anchor:Get() then
            S.anchor, S.anchor_arrival, S.anchor_retry = nil, nil, nil
            S.fountain_recovery, S.fountain_swap, S.fountain_note = nil, nil, nil
        end
    end
    ui.save_poof:SetCallback(function()
        refresh_anchor()
        Controls.sync_menu()
    end)
    ui.save_tp:SetCallback(Controls.sync_menu)
    ui.dodger:SetCallback(Controls.sync_menu)
    ui.anchor:SetCallback(refresh_anchor)
    ui.farm_waves:SetCallback(function()
        S.next_camp_scan = -math.huge
        Controls.sync_menu()
    end)
    ui.farm_gank:SetCallback(function()
        S.farm_watch, S.gank_group = nil, nil
        Controls.sync_menu()
    end)
    ui.farm_avoid:SetCallback(function()
        S.ambushes = {}
        S.next_farm = -math.huge
    end)
    function Farm.release_guard(r)
        r.auto_farm, r.farm_danger, r.farm_hit, r.farm_check = nil, nil, nil, nil
    end
    function Farm.reset_guard()
        for _, r in pairs(S.records) do Farm.release_guard(r) end
    end
    ui.farm_rescue:SetCallback(Farm.reset_guard)
    ui.farm_enable:SetCallback(function()
        S.next_camp_scan, S.next_farm = -math.huge, -math.huge
        if not ui.farm_enable:Get() then
            Farm.reset_guard()
            S.farm_watch, S.gank_group = nil, nil
            S.runes, S.rune_claims, S.farm_targets = {}, nil, nil
            Utils.clear_list(S.camp_btns)
        end
        Controls.sync_menu()
    end)
    ui.synergy:SetCallback(Controls.sync_menu)
    ui.smart:SetCallback(Controls.sync_menu)
    ui.wg:SetCallback(function()
        S.wg, S.wg_recheck, S.wg_audit, S.wg_observe_at, S.wg_audit_config = nil, nil, nil, nil, nil
        Controls.sync_menu()
    end)
    ui.wg_prediction:SetCallback(Controls.sync_menu)
    ui.smart_farm:SetCallback(Controls.sync_menu)
    ui.farm_markers:SetCallback(Controls.sync_menu)
    ui.farm_poof:SetCallback(Controls.sync_menu)
    ui.hud_enable:SetCallback(function()
        Controls.sync_menu()
        performance.reset_sample(performance.hud)
    end)
    ui.hud_layout:SetCallback(function()
        Controls.sync_menu()
        clear_hud()
        performance.reset_sample(performance.hud)
    end)
    ui.hud_dock:SetCallback(function()
        clear_hud()
        Controls.sync_menu()
        performance.reset_sample(performance.hud)
    end)
    ui.hud_scale:SetCallback(function() performance.reset_sample(performance.hud) end)
    ui.hud_head_nums:SetCallback(Controls.sync_menu)
    ui.perf_enable:SetCallback(performance.configure, true)
end

function Utils.rint(v) return math.floor((tonumber(v) or 0) + 0.5) end

function Utils.storage()
    if not db then return end
    if db.openai_five == nil then db.openai_five = {} end
    local branch = db.openai_five
    if type(branch) == "userdata" and type(branch.to_table) == "function" then return branch end
end

local order = Enum.UnitOrder
local passed = Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY
local function alive(u) return u and Entity.IsEntity(u) and Entity.IsAlive(u) end
local function pos(u) return Entity.GetAbsOrigin(u) end
local function index(u) return Entity.GetIndex(u) end
local function distance(a, b)
    if not a or not b then return math.huge end
    local x, y = a.x - b.x, a.y - b.y
    return math.sqrt(x * x + y * y)
end
local function distance2(a, b)
    if not a or not b then return math.huge end
    local x, y = a.x - b.x, a.y - b.y
    return x * x + y * y
end
local function offset(origin, toward, length)
    local d = distance(origin, toward)
    if d < 1 then return origin end
    return Vector(
        origin.x + (toward.x - origin.x) * length / d,
        origin.y + (toward.y - origin.y) * length / d,
        origin.z
    )
end
local function state(u, flag) return NPC.HasState(u, flag) end
local M = Enum.ModifierState
local function absent(u)
    return not alive(u)
        or state(u, M.MODIFIER_STATE_OUT_OF_GAME)
        or NPC.HasModifier(u, K.MOD_DIG)
        or NPC.HasModifier(u, "modifier_meepo_fling_held")
end
local function record(u)
    if u and Entity.IsEntity(u) then
        local r = S.records[index(u)]
        if r and r.unit == u then return r end
    end
end
local function manually_controlled(r) return r and (r.combo_override or -math.huge) > S.now end
local function report_block(u, key, value)
    if ui.rescue_trace:Get() and (key:sub(1, 14) == "mc_reason_poof" or key == "mc_capture_laguna_risk") then
        Trace.rescue_change(u, "blocked", key, key .. (value and " value=" .. tostring(value) or ""))
    end
    if not ui.hud_enable:Get() then return end
    local r = record(u)
    if not r then return end
    r.block_seen = r.block_seen or {}
    local previous = r.block_seen[key]
    r.block_seen[key] = S.now
    if previous and S.now - previous < 0.8 then
        if r.notice and r.notice.key == key then r.notice.value = value end
        return
    end
    r.notice = { key = key, value = value, until_at = S.now + 1.25 }
end
function Unit.hp_pct(u) return 100 * Entity.GetHealth(u) / math.max(1, Entity.GetMaxHealth(u)) end
function Unit.mp_pct(u) return 100 * NPC.GetMana(u) / math.max(1, NPC.GetMaxMana(u)) end
function Unit.is_anchor(u) return u == S.anchor end
function Unit.is_saving(u, now)
    local r = record(u)
    return r
        and (
            r.save_until > now
            or r.recover_hp ~= nil
            or r.recover_hold
            or r.save_landing
            or (S.fountain_recovery and S.fountain_recovery.unit == u)
            or (r.carry and r.carry.mode == "save")
        )
end
local function hold_for_recovery(u, threshold)
    local r = record(u)
    if not r then return end
    r.dig_rejoin = nil
    local recovery = math.min(85, math.max(60, threshold + 12))
    if Unit.hp_pct(u) < recovery then r.recover_hp = math.max(r.recover_hp or 0, recovery) end
    if ui.combo_key:IsDown() then
        r.recover_hold, S.has_recovery_hold = true, true
    end
end
function Unit.respawn_rem(u, now)
    if not u or not Entity.IsEntity(u) or alive(u) then return 0 end
    local hero = (not S.main or not Entity.IsEntity(S.main) or alive(S.main)) and u or S.main
    return math.max(0, math.ceil((Hero.GetRespawnTime(hero) or now) - now))
end
local function immune(u)
    return state(u, M.MODIFIER_STATE_DEBUFF_IMMUNE)
        or state(u, M.MODIFIER_STATE_MAGIC_IMMUNE)
        or state(u, M.MODIFIER_STATE_INVULNERABLE)
end
local function targetable(u)
    return alive(u)
        and not Entity.IsDormant(u)
        and NPC.IsVisible(u)
        and not state(u, M.MODIFIER_STATE_INVULNERABLE)
        and not state(u, M.MODIFIER_STATE_OUT_OF_GAME)
end
local function special(a, key) return a and Ability.GetLevelSpecialValueFor(a, key, -1) or 0 end
local function remaining(u, names)
    local rem = 0
    for _, name in ipairs(names) do
        local mod = NPC.GetModifier(u, name)
        if mod then rem = math.max(rem, (Modifier.GetDieTime(mod) or 0) - S.now) end
    end
    return rem
end
local function control(u)
    if not NPC.IsStunned(u) and not state(u, M.MODIFIER_STATE_ROOTED) then return 0 end
    if S.control_unit == u and S.control_at == S.now then return S.control_left end
    local mask = (1 << M.MODIFIER_STATE_STUNNED) | (1 << M.MODIFIER_STATE_ROOTED)
    local left = 0.10
    for _, mod in ipairs(NPC.GetModifiers(u) or EMPTY) do
        local enabled = Modifier.GetState(mod)
        if enabled and (enabled & mask) ~= 0 then left = math.max(left, (Modifier.GetDieTime(mod) or 0) - S.now) end
    end
    S.control_unit, S.control_at, S.control_left = u, S.now, left
    return left
end
local function projected_position(unit, point, delay, locked, cap)
    if delay <= locked or not NPC.IsRunning(unit) or NPC.IsTurning(unit) then return point end
    local rotation = Entity.GetRotation(unit)
    if not rotation then return point end
    local lead = NPC.GetMoveSpeed(unit) * (delay - locked)
    if cap then lead = math.min(lead, cap) end
    return point + rotation:GetForward() * lead
end
local function combo_scope(u, point)
    local mode = ui.combo_who:Get()
    return mode == 0 or (mode == 1 and S.sel[index(u)]) or (mode == 2 and distance(pos(u), point) <= 1850)
end
local function find_nearest(location, units, predicate, limit)
    local best, dist = nil, limit or math.huge
    for _, u in ipairs(units) do
        if alive(u) and (not predicate or predicate(u)) then
            local d = distance(location, pos(u))
            if d <= dist then
                best, dist = u, d
            end
        end
    end
    return best, dist
end
local function enemy_at(location, radius, real_only)
    local best, dist = nil, radius
    for _, entry in ipairs(S.enemies) do
        local d = distance(location, entry.pos)
        if d <= dist and (not real_only or entry.real) and targetable(entry.u) then
            best, dist = entry.u, d
        end
    end
    return best
end
do
    Windguild.specs = {
        { "XAbility", "GetAOERadius", "number" },
        { "XAbility", "GetEffectiveCastRange", "number" },
        { "XAbility", "GetLinearProjectileLength", "number" },
        { "XAbility", "GetLinearProjectileSpeed", "number" },
        { "XAbility", "GetTrackingProjectileSpeed", "number" },
        { "XAbility", "GetStartWidth", "number" },
        { "XAbility", "GetImpactDelay", "number" },
        { "XNPC", "IsAttackImmune", "boolean" },
        { "JungleCreepsManager", "is_neutral_creep", "boolean" },
        { "LaneCreepsManager", "is_lane_creep", "boolean" },
        { "LIB_DAMAGE_PREDICTION", "predict", "table" },
    }

    function Windguild.resolve(spec)
        local name, key = spec[1], spec[2]
        local lib
        if name == "XAbility" or name == "XNPC" then
            if type(XHelpers) == "table" then lib = XHelpers[name] end
        elseif name == "JungleCreepsManager" then
            lib = JungleCreepsManager
        elseif name == "LaneCreepsManager" then
            lib = LaneCreepsManager
        elseif name == "LIB_DAMAGE_PREDICTION" then
            lib = LIB_DAMAGE_PREDICTION
        end
        if type(lib) == "table" and type(lib[key]) == "function" then return lib, lib[key] end
    end

    function Windguild.scan()
        local old = S.wg or EMPTY
        local next_map, found = {}, 0
        for _, spec in ipairs(Windguild.specs) do
            local key = spec[2]
            local lib, fn = Windguild.resolve(spec)
            if fn then
                local prior = old[key]
                if prior and prior.lib == lib and prior.fn == fn then
                    next_map[key] = prior
                else
                    next_map[key] = { lib = lib, fn = fn, expected = spec[3], valid = 0, empty = 0 }
                end
                found = found + 1
            end
        end
        S.wg = next_map
        return found
    end

    function Windguild.log(m, key, status, value)
        if not ui.rescue_trace:Get() or m.logged == status then return end
        m.logged = status
        Log.Write("[OpenAI Five] Windguild " .. key .. " " .. status .. " " .. tostring(value))
    end

    local function finite_number(value) return type(value) == "number" and value > -math.huge and value < math.huge end

    local function forecast_error(result)
        if result.lethal_curtime ~= nil then
            if not finite_number(result.lethal_curtime) then return "invalid lethal_curtime" end
        elseif type(result.attacks) ~= "table" and not finite_number(result.hp) then
            return "unknown forecast format"
        end
    end

    function Windguild.call(key, ...)
        local method = S.wg and S.wg[key]
        if not method or method.failed or not ui.wg:Get() then return end
        local value = method.fn(method.lib, ...)
        if value == nil then
            method.empty = method.empty + 1
            return
        end
        if type(value) ~= method.expected then
            method.failed = "expected " .. method.expected .. ", got " .. type(value)
        elseif key == "predict" then
            method.failed = forecast_error(value)
        elseif method.expected == "number" and (not finite_number(value) or value < 0) then
            method.failed = "invalid number"
        end
        if method.failed then
            Windguild.log(method, key, "error", method.failed)
            return
        end
        if value == 0 then
            method.zero = (method.zero or 0) + 1
            return value
        end
        method.valid = method.valid + 1
        if method.valid == 1 then Windguild.log(method, key, "ok", method.expected) end
        return value
    end

    function Windguild.number(key, ability, limit)
        if not ability or not ui.wg:Get() or not S.wg or not S.wg[key] then return 0 end
        local value = Windguild.call(key, ability, {})
        return value and value > 0 and value <= limit and value or 0
    end

    function Windguild.report()
        local found = Windguild.scan()
        local passed, failed = 0, 0
        for _, spec in ipairs(Windguild.specs) do
            local m = S.wg[spec[2]]
            local state = "missing"
            if m then
                if m.failed then
                    failed = failed + 1
                elseif m.valid > 0 then
                    passed = passed + 1
                end
                state = string.format(
                    "valid=%d nil=%d zero=%d status=%s",
                    m.valid,
                    m.empty,
                    m.zero or 0,
                    m.failed or (m.valid > 0 and "ok" or "unverified")
                )
            end
            Log.Write("[OpenAI Five] Windguild " .. spec[1] .. "." .. spec[2] .. " " .. state)
        end
        local text = string.format(L("mc_wg_summary"), found, #Windguild.specs, passed, failed)
        Log.Write("[OpenAI Five] " .. text)
        Render.CenteredNotification(text, 4)
    end

    function Windguild.attackable(u)
        if state(u, M.MODIFIER_STATE_ATTACK_IMMUNE) then return false end
        return Windguild.call("IsAttackImmune", u) ~= true
    end

    function Windguild.event(r, event, detail)
        if not r or not S.wg_audit or not ui.rescue_trace:Get() then return end
        Log.Write(
            string.format(
                "[OpenAI Five] WGtest t=%.3f id=%d slot=%d %s %s",
                GlobalVars.GetCurTime(),
                index(r.unit),
                r.slot,
                event,
                detail or ""
            )
        )
    end

    function Windguild.burst_time(r, hp)
        if hp <= 0 or hp > 45 or not r.dig_chain or S.now - r.dig_chain > 0.25 then return end
        local rate = r.hp_loss_rate or 0
        if r.hp_sample_at and r.hp_sample then
            rate = math.max(rate, (r.hp_sample - hp) / math.max(0.20, S.now - r.hp_sample_at))
        end
        if rate >= 15 then return math.max(0.03, hp / rate) end
    end

    function Windguild.prediction(u, r, horizon)
        local method = S.wg and S.wg.predict
        if
            not method
            or method.failed
            or not ui.wg:Get()
            or not ui.wg_prediction:Get()
            or not ui.smart:Get()
            or absent(u)
        then
            r.wg_lethal, r.wg_confirmed, r.wg_last = nil, nil, nil
            return
        end
        local danger = r.wg_lethal
            or (r.forecast and r.forecast.soon > 0)
            or (r.hurt and S.now - r.hurt <= 0.35 and r.hp and r.hp <= ui.save_dig_hp:Get() + 20)
        local interval = danger and 0.05 or 0.15
        if r.wg_last and S.now - r.wg_last < interval then return end
        r.wg_last = S.now
        local previous = r.wg_lethal
        r.wg_lethal, r.wg_confirmed = nil, nil
        if not previous and not r.forecast and not (r.hurt and S.now - r.hurt < 0.7) and not enemy_at(pos(u), 1250) then
            return
        end
        local hp, max_hp = Entity.GetHealth(u), Entity.GetMaxHealth(u)
        if type(hp) ~= "number" or type(max_hp) ~= "number" or not (hp > 0 and hp <= max_hp) then return end
        local result = Windguild.call("predict", u, { hp = hp, max_hp = max_hp, predict_count = 3 })
        if not result then return end
        local lethal = result.lethal_curtime
        local dt = lethal and lethal > 0 and lethal - GlobalVars.GetCurTime() or nil
        if S.wg_audit then r.wg_test_at = GlobalVars.GetCurTime() end
        if S.wg_audit and previous and not (dt and dt > 0 and dt <= horizon) then
            Windguild.event(r, "withdrawn", string.format("hp=%.0f", hp))
        end
        if not dt or not (dt > 0 and dt <= horizon) then return end
        local raw = dt
        if r.burst_eta then dt = math.min(dt, r.burst_eta) end
        r.wg_lethal = S.now + dt
        r.wg_confirmed = previous and previous > S.now and math.abs(previous - r.wg_lethal) <= 0.25
        if S.wg_audit then
            Windguild.event(
                r,
                "forecast",
                string.format(
                    "due=%.3f raw_due=%.3f hp=%.0f confirmed=%s early=%s",
                    result.lethal_curtime - raw + dt,
                    result.lethal_curtime,
                    hp,
                    tostring(not not r.wg_confirmed),
                    tostring(ui.wg_dig:Get())
                )
            )
        end
        if ui.dx:Get() and (not r.wg_logged or S.now - r.wg_logged > 1) then
            DodgeStats.add(
                r,
                "mc_wg_lethal",
                "Windguild",
                string.format("lethal_in=%.2f", dt),
                string.format(" %.1f s", dt)
            )
            r.wg_logged = S.now
        end
    end

    function Windguild.sample(key, unit)
        local m = S.wg and S.wg[key]
        if not m or m.failed or m.valid > 0 or (m.samples or 0) >= 3 or not unit then return end
        m.samples = (m.samples or 0) + 1
        if m.expected == "boolean" then
            Windguild.call(key, unit)
        elseif Ability.GetLevel(unit) > 0 then
            Windguild.call(key, unit, {})
        else
            m.samples = m.samples - 1
        end
    end

    function Windguild.observe(main)
        S.wg_observe_at = S.now + 1
        S.wg_audit = false
        if not ui.wg:Get() or not ui.rescue_trace:Get() or not S.wg then return end
        local phase = GameRules.GetGameState()
        if
            phase ~= Enum.GameState.DOTA_GAMERULES_STATE_PRE_GAME
            and phase ~= Enum.GameState.DOTA_GAMERULES_STATE_GAME_IN_PROGRESS
        then
            return
        end
        local cheats = ConVar.Find("sv_cheats")
        if not cheats or not ConVar.GetBool(cheats) then return end
        S.wg_audit = true
        local config = string.format(
            "hybrid=1 smart=%s predict=%s auto=%s early=%s threshold=%d dodge=%s",
            tostring(ui.smart:Get()),
            tostring(ui.wg_prediction:Get()),
            tostring(ui.save_dig:Get()),
            tostring(ui.wg_dig:Get()),
            ui.save_dig_hp:Get(),
            tostring(ui.dodger:Get())
        )
        if S.wg_audit_config ~= config then
            S.wg_audit_config = config
            Windguild.event(record(main), "config", config)
        end
        Windguild.sample("IsAttackImmune", main)
        local net = NPC.GetAbility(main, K.NET)
        Windguild.sample("GetEffectiveCastRange", net)
        Windguild.sample("GetAOERadius", net)
        for _, e in ipairs(S.enemies) do
            if alive(e.u) and not Entity.IsDormant(e.u) then
                local hero = NPC.GetUnitName(e.u)
                if hero == "npc_dota_hero_lina" then
                    local wave = NPC.GetAbility(e.u, "lina_dragon_slave")
                    Windguild.sample("GetLinearProjectileLength", wave)
                    Windguild.sample("GetLinearProjectileSpeed", wave)
                    Windguild.sample("GetStartWidth", wave)
                    Windguild.sample("GetImpactDelay", NPC.GetAbility(e.u, "lina_light_strike_array"))
                elseif hero == "npc_dota_hero_queenofpain" then
                    Windguild.sample("GetTrackingProjectileSpeed", NPC.GetAbility(e.u, "queenofpain_shadow_strike"))
                elseif hero == "npc_dota_hero_vengefulspirit" then
                    Windguild.sample("GetTrackingProjectileSpeed", NPC.GetAbility(e.u, "vengefulspirit_magic_missile"))
                end
            end
        end
        local j, l = S.wg.is_neutral_creep, S.wg.is_lane_creep
        local need_j = j and j.valid == 0 and not j.failed and (j.samples or 0) < 3
        local need_l = l and l.valid == 0 and not l.failed and (l.samples or 0) < 3
        if not need_j and not need_l then return end
        if (S.wg_creep_scans or 0) >= 180 then return end
        S.wg_creep_scans = (S.wg_creep_scans or 0) + 1
        for _, u in ipairs(NPCs.GetAll(Enum.UnitTypeFlags.TYPE_CREEP | Enum.UnitTypeFlags.TYPE_LANE_CREEP) or EMPTY) do
            if alive(u) and not Entity.IsDormant(u) and NPC.IsVisible(u) then
                if need_j and NPC.IsNeutral(u) and not NPC.IsBoss(u) then
                    Windguild.sample("is_neutral_creep", u)
                    need_j = false
                elseif need_l and NPC.IsLaneCreep(u) then
                    Windguild.sample("is_lane_creep", u)
                    need_l = false
                end
                if not need_j and not need_l then break end
            end
        end
    end

    function Windguild.lethal_before(r, duration)
        if
            not (
                r
                and r.wg_confirmed
                and r.wg_lethal
                and r.wg_lethal > S.now
                and ui.wg:Get()
                and ui.wg_prediction:Get()
                and ui.smart:Get()
            )
        then
            return false
        end
        return r.wg_lethal - S.now <= duration
    end

    function Windguild.urgent(r)
        if not Windguild.lethal_before(r, 0.75) then return false end
        local left = r.wg_lethal - S.now
        if left <= 0.55 then return true end
        if not r.hp then return false end
        local incoming = r.forecast and r.forecast.soon or 0
        local rate = Rescue.dig_rate(r, r.hp)
        return r.hp - math.max(incoming, rate * 0.5) <= ui.save_dig_hp:Get() and (incoming > 0 or rate >= 20)
    end

    function Windguild.early_dig(r)
        return ui.save_dig:Get() and ui.wg_dig:Get() and Windguild.urgent(r)
    end
end

function Farm.update_watch()
    if not ui.farm_enable:Get() or not ui.farm_gank:Get() then
        S.farm_watch, S.gank_group = nil, nil
        return
    end
    local watch, groups = S.farm_watch or {}, S.gank_group or {}
    S.farm_watch, S.gank_group = watch, groups
    local now, window = S.now, ui.farm_gank_window:Get()
    S.gank_mid, S.gank_count, S.gank_radius =
        ui.farm_gank_mid:Get(), ui.farm_gank_count:Get(), ui.farm_gank_radius:Get()
    local changed, confirmed = false, false
    for _, entry in ipairs(S.enemies) do
        local u = entry.u
        if not NPC.IsMeepoClone(u) then
            local player = Hero.GetPlayerID(u)
            if player and player >= 0 then
                local e = watch[player]
                if not e or e.u ~= u then
                    if e and e.event then e.event.clear = true end
                    e = { u = u }
                    watch[player] = e
                end
                if e.event then
                    e.visible_since = e.visible_since or now
                    if now - e.visible_since >= 2 then
                        e.event.clear = true
                        e.event, e.visible_since = nil, nil
                        changed = true
                    end
                end
                e.at, e.pos, e.pending = now, entry.pos, nil
                local left = remaining(u, K.MOD_TP)
                e.tp_end = left > 0 and now + left or nil
            end
        end
    end
    for id, e in pairs(watch) do
        if not alive(e.u) or NPC.IsIllusion(e.u) then
            if e.event then
                e.event.clear, changed = true, true
            end
            watch[id] = nil
        elseif e.at < now then
            e.visible_since = nil
            if e.event then
                if now - e.event.at > 10 + window then watch[id] = nil end
            elseif not e.pending and e.tp_end and math.abs(now - e.tp_end) <= 0.25 then
                watch[id] = nil
            else
                e.pending = e.pending or now
                if now - e.pending >= 0.4 - 0.00001 then
                    e.event = { at = e.pending, pos = e.pos }
                    confirmed = true
                end
            end
        end
    end
    if confirmed then
        local latest = -math.huge
        for _, e in pairs(watch) do
            if e.event and not e.visible_since then latest = math.max(latest, e.event.at) end
        end
        local members = {}
        for _, e in pairs(watch) do
            if e.event and not e.visible_since and latest - e.event.at <= window + 0.00001 then
                members[#members + 1] = e.event
            end
        end
        if #members >= 2 and now < latest + 10 then
            groups[#groups + 1] = { members = members, expires = latest + 10 }
            changed = true
        end
    end
    for i = #groups, 1, -1 do
        local group = groups[i]
        local count = 0
        for _, event in ipairs(group.members) do
            if not event.clear then count = count + 1 end
        end
        if now >= group.expires or count < 2 then
            table.remove(groups, i)
            changed = true
        end
    end
    if changed then S.next_farm = now end
end

function Farm.gank_threshold(point)
    local mid = math.abs(point.x - point.y) <= 1500 and math.abs(point.x + point.y) <= 10000
    return mid and S.gank_mid or S.gank_count
end

function Farm.gank_near(point, retreat_from)
    if not point or not S.gank_group or #S.gank_group == 0 then return false end
    local threshold = Farm.gank_threshold(point)
    if retreat_from then threshold = math.min(threshold, Farm.gank_threshold(retreat_from)) end
    for _, group in ipairs(S.gank_group) do
        if S.now < group.expires then
            local count = 0
            for _, event in ipairs(group.members) do
                if not event.clear and distance(point, event.pos) <= S.gank_radius then
                    count = count + 1
                    if count >= threshold then return true end
                end
            end
        end
    end
    return false
end

local function world(main, player)
    local sel = S.sel
    for id in pairs(sel) do
        sel[id] = nil
    end
    for _, u in ipairs(Player.GetSelectedUnits(player) or EMPTY) do
        if Entity.IsEntity(u) then sel[index(u)] = true end
    end
    if S.now < S.next_world then return end
    S.next_world = S.now + 0.10
    local seen, ranks, team, owner = {}, {}, Entity.GetTeamNum(main), Player.GetPlayerID(player)
    local smart = ui.smart:Get()
    local units, enemies, farm_allies = { main }, {}, {}
    local enemy_count = 0
    for _, u in ipairs(Heroes.GetAll() or EMPTY) do
        if u ~= main and Entity.IsEntity(u) and not NPC.IsIllusion(u) then
            local id = index(u)
            if NPC.IsMeepoClone(u) and Hero.GetPlayerID(u) == owner then
                if not seen[id] then
                    seen[id] = true
                    units[#units + 1] = u
                    local ult = NPC.GetAbility(u, K.CARRY)
                    ranks[id] = ult and CustomEntities.GetMeepoIndex(ult) or nil
                end
            elseif Entity.GetTeamNum(u) == team then
                if
                    not absent(u)
                    and not Entity.IsDormant(u)
                    and not NPC.HasModifier(u, "modifier_monkey_king_fur_army_soldier")
                then
                    farm_allies[#farm_allies + 1] = pos(u)
                end
            elseif not NPC.HasModifier(u, "modifier_monkey_king_fur_army_soldier") then
                if alive(u) then
                    enemy_count = enemy_count + 1
                    if not Entity.IsDormant(u) and NPC.IsVisible(u) then
                        local p = pos(u)
                        local entry = { u = u, pos = Vector(p.x, p.y, p.z or 0), at = S.now }
                        entry.real = not NPC.IsIllusion(u)
                        local previous = S.memory[id]
                        if previous and previous.u == u and S.now - previous.at <= 0.20 then
                            entry.previous, entry.previous_at = previous.pos, previous.at
                        end
                        S.memory[id] = entry
                        enemies[#enemies + 1] = entry
                    end
                else
                    S.memory[id] = nil
                end
            end
        end
    end
    table.sort(units, function(a, b)
        if a == b then return false end
        if a == main then return true end
        if b == main then return false end
        local ia, ib = index(a), index(b)
        local ra, rb = ranks[ia] or math.huge, ranks[ib] or math.huge
        if ra ~= rb then return ra < rb end
        return ia < ib
    end)
    local records, by_id = {}, {}
    S.chrono_positions = nil
    for slot, u in ipairs(units) do
        local id = index(u)
        local r = S.records[id]
        if not r or r.unit ~= u then
            S.farm_assign[id] = nil
            r = { unit = u, until_at = -math.huge, manual = -math.huge, save_until = -math.huge }
            if u ~= main and #S.units > 0 then r.join_after = S.now + 0.35 end
        end
        records[id], by_id[id], r.slot = r, u, slot
        if alive(u) then
            r.chrono_frozen = NPC.HasModifier(u, "modifier_faceless_void_chronosphere_freeze")
            if r.chrono_frozen and ui.safe_combo:Get() then
                S.chrono_positions = S.chrono_positions or {}
                S.chrono_positions[#S.chrono_positions + 1] = pos(u)
            end
            if r.escape_cast then Rescue.update_escape_cast(u, r) end
            r.spawn_guard = NPC.HasModifier(u, "modifier_fountain_invulnerability")
            if not r.spawn_guard then r.spawn_retry = nil end
            local hp = Unit.hp_pct(u)
            if r.hp and hp < r.hp then
                r.hurt = S.now
                r.hurt_at_home = distance2(pos(u), S.fountain) <= 562500
            end
            if r.hp and r.hp - hp >= 1 then
                if r.dig_hit and S.now - r.dig_hit <= 0.35 then r.dig_chain = S.now end
                r.dig_hit = S.now
            elseif r.hp and hp - r.hp >= 2 then
                r.dig_hit, r.dig_chain = nil, nil
                r.hp_sample_at, r.hp_sample, r.hp_loss_rate = S.now, hp, 0
            end
            local elapsed = r.hp_sample_at and S.now - r.hp_sample_at
            if not elapsed or elapsed >= 0.30 then
                r.hp_loss_rate = elapsed and elapsed <= 0.65 and math.max(0, r.hp_sample - hp) / elapsed or 0
                r.hp_sample_at, r.hp_sample = S.now, hp
            end
            r.burst_eta = smart and Windguild.burst_time(r, hp) or nil
            if smart and state(u, M.MODIFIER_STATE_HEXED) then
                r.hex_recovery = S.now + 0.75
            end
            r.hp = hp
            if r.recover_hp and hp >= r.recover_hp then r.recover_hp = nil end
            if r.manual_home and not r.recover_hp and hp >= 85 and S.fountain then
                local near_base = distance(pos(u), S.fountain) < 1250
                if not near_base or (hp >= 92 and Unit.mp_pct(u) >= 65) then r.manual_home = nil end
            end
        else
            if r.hp and ui.dx:Get() and (not r.dx_kill or S.now - r.dx_kill > 1) then
                DodgeStats.add(r, "mc_dx_dead", nil, string.format("hp_before=%.0f%% source_unavailable", r.hp))
            end
            r.spawn_guard, r.spawn_retry = nil, nil
            r.hp, r.hurt, r.stack, r.travel, r.last_order = nil, nil, nil, nil, nil
            r.hp_sample_at, r.hp_sample, r.hp_loss_rate = nil, nil, nil
            r.dig_pending, r.dig_rejoin = nil, nil
            r.dig_issued, r.wg_dig_hold, r.projectiles, r.hurt_at_home = nil, nil, nil, nil
            r.dig_hit, r.dig_chain = nil, nil
            r.notice, r.block_seen = nil, nil
            r.capture_event, r.capture_decision, r.fountain_return = nil, nil, nil
            r.teleport_order, r.precast, r.combat_poof, r.cast_guard = nil, nil, nil, nil
            r.escape_cast, r.shard_retry_until, r.escape_interrupted, r.combo_retry = nil, nil, nil, nil
            r.tp_pending, r.burst_eta, r.hex_recovery, r.shard_pressure = nil, nil, nil, nil
            r.ethereal_until, r.ethereal_sent = nil, nil
            r.incoming_until, r.post_shard, r.hex_tick, r.hex_source = nil, nil, nil, nil
            r.hex_escape, r.last_chance_retry = nil, nil
            r.dispel_until, r.dispel_sent, r.silence_retry, r.tp_tick, r.poof_watch = nil, nil, nil, nil, nil
            r.net_intent = nil
            r.dodge_blink_check, r.dodge_journal, r.rescue_reserve = nil, nil, nil
            r.dx_watch, r.dx_last = nil, nil
            r.forecast, r.rescue_lock, r.farm_status, r.wave_pos = nil, nil, nil, nil
            r.wg_last, r.wg_lethal, r.wg_confirmed, r.wg_logged = nil, nil, nil, nil
            r.healing, r.manual_home, r.farm_rate, r.unblock_until, r.farm_gold = nil, nil, nil, nil, nil
            r.commit_until, r.avoid_id, r.avoid_until = nil, nil, nil
            r.resume_farm, r.ambush_after, r.blocked_goal, r.blocked_until = nil, nil, nil, nil
            Farm.release_guard(r)
            r.fight_until = nil
            r.combo_override, r.external_until, r.manual = nil, nil, -math.huge
            r.manual_dodge_until = nil
            r.swing_at, r.swing_hit, r.swing_target = nil, nil, nil
            S.farm_assign[id] = nil
            r.has_dodge_shot, r.dodge, r.dodge_crown, r.dodge_respite = nil, nil, nil, nil
            r.recover_hp, r.recover_hold, r.save_landing = nil, nil, nil
            r.until_at, r.save_until = -math.huge, -math.huge
        end
    end
    for id in pairs(S.farm_assign) do
        if not by_id[id] then S.farm_assign[id] = nil end
    end
    for id, e in pairs(S.memory) do
        if S.now - e.at > 7.5 or not Entity.IsEntity(e.u) then S.memory[id] = nil end
    end
    for i = #S.ambushes, 1, -1 do
        if S.ambushes[i].expires <= S.now then table.remove(S.ambushes, i) end
    end
    S.farm_allies = farm_allies
    S.units, S.by_id, S.records, S.enemies = units, by_id, records, enemies
    Rescue.refresh_arrivals()
    Farm.update_watch()
    S.missing = math.max(0, enemy_count - #enemies)
    if not ui.save_poof:Get() or not ui.anchor:Get() or #units < 3 then
        S.anchor, S.anchor_arrival, S.anchor_retry = nil, nil, nil
    elseif not record(S.anchor) or not alive(S.anchor) then
        S.anchor, S.anchor_arrival, S.anchor_retry = nil, nil, nil
        S.fountain_swap, S.fountain_recovery = nil, nil
    end
end
local function map_objects()
    if S.now < S.next_map then return end
    S.next_map = S.now + 1.0
    for id, flight in pairs(S.net_flights) do
        if flight.arrival <= S.now then S.net_flights[id] = nil end
    end
    for id, pending in pairs(S.linken_pending) do
        if pending.expires <= S.now then S.linken_pending[id] = nil end
    end
    local team = Entity.GetTeamNum(S.main)
    if not S.fountain or not S.enemy_fountain then
        for _, u in ipairs(NPCs.GetAll(Enum.UnitTypeFlags.TYPE_STRUCTURE) or EMPTY) do
            local name = Entity.IsEntity(u) and NPC.GetUnitName(u)
            if name and name:find("fountain", 1, true) then
                if Entity.GetTeamNum(u) == team then
                    S.fountain = pos(u)
                else
                    S.enemy_fountain = pos(u)
                end
            end
        end
    end
    S.own_towers, S.enemy_towers = {}, {}
    for _, u in ipairs(Towers.GetAll() or EMPTY) do
        if alive(u) then
            local t = Entity.GetTeamNum(u) == team and S.own_towers or S.enemy_towers
            t[#t + 1] = pos(u)
        end
    end
end
local function safe(point, radius)
    if not point or distance2(point, S.enemy_fountain) < 6002500 then return false end
    for _, tower in ipairs(S.enemy_towers) do
        if distance2(point, tower) < 950625 then return false end
    end
    for _, enemy in pairs(S.memory) do
        local age = S.now - enemy.at
        if distance(point, enemy.pos) < radius + math.min(380, age * 70) then return false end
    end
    return true
end
local cast_names = { K.POOF, K.NET, K.DIG, K.CARRY, K.FLING }
function Unit.teleporting(u)
    local r = record(u)
    if not r then return false end
    if r.tp_pending and S.now < r.tp_pending then return true end
    if r.tp_tick ~= S.now then
        local tp = NPC.GetItemByIndex(u, 15)
        r.tp_tick = S.now
        r.tp_active = NPC.HasModifier(u, K.MOD_TP[1])
            or (tp and Ability.GetName(tp) == K.TP and (Ability.IsChannelling(tp) or Ability.IsInAbilityPhase(tp)))
    end
    return not not r.tp_active
end
local function busy(u)
    if NPC.IsChannellingAbility(u) or Unit.teleporting(u) then return true end
    for _, name in ipairs(cast_names) do
        local a = NPC.GetAbility(u, name)
        if a and Ability.IsInAbilityPhase(a) then return true end
    end
    return false
end
local function commandable(u)
    return not absent(u)
        and not NPC.IsStunned(u)
        and not state(u, M.MODIFIER_STATE_HEXED)
        and not state(u, M.MODIFIER_STATE_COMMAND_RESTRICTED)
        and not NPC.HasModifier(u, K.MOD_DUEL)
end
local function trace_order(u, origin, kind, ability, tag, until_at, target, point)
    local order_trace, capture, rescue = ui.order_trace:Get(), ui.capture:Get(), ui.rescue_trace:Get()
    if not (order_trace or capture or rescue) then return end
    local r = record(u)
    if not r then return end
    local label = ability and Entity.IsEntity(ability) and Entity.IsAbility(ability) and Ability.GetName(ability) or nil
    if capture and label == "item_ethereal_blade" then
        r.capture_event = { key = "mc_capture_ethereal", until_at = S.now + 2.2 }
    elseif capture and tag == "mcl_save_bkb" then
        r.capture_event = { key = "mc_capture_bkb", until_at = S.now + 2.2 }
    elseif capture and tag == "mcl_anchor_swap" then
        r.capture_event = { key = "mc_capture_anchor_swap", until_at = S.now + 2.2 }
    elseif capture and tag == "mcl_escape" then
        r.capture_event = { key = "mc_capture_escape", until_at = S.now + 1.8 }
    end
    if
        rescue
        and (label == K.POOF or label == K.DIG or label == K.TP or Orders.emergency_orders[tag] or tag == "mcl_farm_escape" or tag == "mcl_farm_retreat" or label == "item_ethereal_blade")
        and (not label or origin == "openai_five" or Ability.GetOwner(ability) == u)
    then
        Trace.rescue_order(u, origin, kind, label, tag, target, point)
        if label == K.DIG and tag ~= "mcl_dodge_dig" then
            Log.Write(
                string.format(
                    "[OpenAI Five] Dig %.2f order meepo=#%d origin=%s reason=%s hp=%.0f%%",
                    GameRules.GetDOTATime(false, false),
                    r.slot,
                    origin,
                    tag or "none",
                    Unit.hp_pct(u)
                )
            )
        end
    end
    if not order_trace then return end
    S.order_trace = S.order_trace or {}
    S.order_trace[#S.order_trace + 1] = {
        time = S.now,
        unit = index(u),
        main = u == S.main,
        origin = origin,
        order_type = kind,
        ability = label,
        identifier = tag ~= "" and tag or nil,
        yield_until = until_at,
    }
    if #S.order_trace > 64 then table.remove(S.order_trace, 1) end
    local order_name = tostring(kind or "-")
    local signature = origin .. ":" .. order_name .. ":" .. (label or "") .. ":" .. (tag or "")
    if signature ~= r.trace_signature then
        r.trace_signature = signature
        Log.Write(
            string.format(
                "[OpenAI Five] %.2f Meepo #%d %s order=%s %s %s",
                S.now,
                index(u),
                origin,
                order_name,
                label or "",
                tag or ""
            )
        )
    end
end
Orders.emergency_orders = {
    mcl_dig = true,
    mcl_escape = true,
    mcl_dispel = true,
    mcl_dispel_self = true,
    mcl_save_pickup = true,
    mcl_release_safe = true,
    mcl_tp_home = true,
    mcl_pike = true,
    mcl_save_ethereal = true,
    mcl_save_net = true,
    mcl_save_retreat = true,
    mcl_abort_poof_for_dig = true,
    mcl_abort_poof_for_save = true,
    mcl_save_bkb = true,
    mcl_cast_dodge = true,
    mcl_dodge_cancel_poof = true,
    mcl_dodge_dig = true,
    mcl_dodge_blink = true,
    mcl_dodge_force = true,
    mcl_cast_guard = true,
}
local function yielding(u, emergency)
    if not ui.synergy:Get() then return false end
    local r = record(u)
    if not r then return false end
    if S.now < (r.external_until or -math.huge) then return true end
    if S.queue_at ~= S.now then
        local previous = S.queued or {}
        S.queue_at, S.queued = S.now, {}
        if Humanizer and type(Humanizer.GetOrderQueue) == "function" then
            local queue = Humanizer.GetOrderQueue()
            for _, entry in ipairs(type(queue) == "table" and queue or EMPTY) do
                if entry.player == S.player then
                    local kind = entry.orderType
                    local moving = kind == order.DOTA_UNIT_ORDER_MOVE_TO_POSITION
                        or kind == order.DOTA_UNIT_ORDER_MOVE_TO_TARGET
                        or kind == order.DOTA_UNIT_ORDER_ATTACK_MOVE
                        or kind == order.DOTA_UNIT_ORDER_ATTACK_TARGET
                    local priority = moving and 1 or 2
                    local function mark(id) S.queued[id] = math.max(S.queued[id] or 0, priority) end
                    if entry.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_SELECTED_UNITS then
                        for id in pairs(S.sel) do
                            mark(id)
                        end
                    elseif entry.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_HERO_ONLY then
                        mark(index(S.main))
                    elseif entry.unit and Entity.IsEntity(entry.unit) then
                        mark(index(entry.unit))
                    end
                end
            end
        end
        if ui.order_trace:Get() then
            for id in pairs(S.queued) do
                if not previous[id] and S.by_id[id] then trace_order(S.by_id[id], "humanizer_queue") end
            end
        end
    end
    return (S.queued[index(u)] or 0) >= (emergency and 2 or 1)
end
local function free(u, claim, emergency)
    local r = record(u)
    if not r or r.until_at > S.now or (r.carry and r.carry ~= claim) or not commandable(u) then return false end
    if not claim and NPC.HasModifier(u, "modifier_meepo_fling_held_caster") then return false end
    if r.taunt_at ~= S.now then
        r.taunt_at, r.taunt = S.now, Unit.taunt_mod(u)
    end
    return not r.taunt and not yielding(u, emergency) and not busy(u)
end
local function castable(u, a, item)
    if not a or not commandable(u) or Ability.IsHidden(a) or not Ability.IsActivated(a) then return false end
    if item then
        if state(u, M.MODIFIER_STATE_MUTED) or not Item.IsItemEnabled(a) then return false end
    elseif NPC.IsSilenced(u) then
        return false
    end
    return Ability.IsCastable(a, NPC.GetMana(u))
end
function Unit.can_cast(u, a)
    if not a then return false end
    local name = Ability.GetName(a)
    if not castable(u, a, name:sub(1, 5) == "item_") then return false end
    if
        state(u, M.MODIFIER_STATE_ROOTED)
        and (Ability.GetBehavior(a) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_ROOT_DISABLES) ~= 0
    then
        return false
    end
    return name ~= K.POOF or not Ability.GetAltCastState(a)
end
local function reach(u, a)
    local range = math.max(0, Ability.GetCastRange(a) or 0)
    if
        range == 0
        and Ability.GetName(a) == K.CARRY
        and (Ability.GetBehavior(a) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) ~= 0
    then
        range = 250
    end
    return range + (NPC.GetCastRangeBonus(u) or 0)
end
Farm.player_orders = {
    mcl_manual_poof = true, mcl_gather_weak = true, mcl_gather_anchor = true,
    mcl_all_home = true, mcl_cursor_net = true, mcl_spread_net = true,
}
function Rescue.ice_floor(u)
    if not ui.smart:Get() then return 0 end
    local mod = NPC.GetModifier(u, "modifier_ice_blast")
    if not mod then return 0 end
    local kill = special(Modifier.GetAbility(mod), "kill_pct")
    return kill > 0 and math.min(100, kill) or 18
end

function Rescue.tp_survives(u, r, tp, hp)
    if NPC.HasModifier(u, "modifier_life_stealer_infest_enemy_hero") then return false end
    if hp <= 3 and r and r.hurt and S.now - r.hurt <= 1 then return false end
    local channel = special(tp, "tooltip_channel_time")
    local duration = (channel > 0 and channel or 3) + Rescue.escape_delay(r) + 0.15
    local f = r and r.forecast
    if f and (f.control or math.huge) <= duration then return false end
    local rate = r and r.hurt and S.now - r.hurt <= 0.55 and r.hp_loss_rate or 0
    return hp - Rescue.ice_floor(u) > math.max(rate * duration, f and f.loss or 0)
end

function Rescue.coil_blocks(u, kind, target, a, tag)
    if not NPC.HasModifier(u, "modifier_puck_coiled") then return false end
    if kind == order.DOTA_UNIT_ORDER_ATTACK_TARGET and target then
        return distance(pos(u), pos(target)) > NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(target)
    end
    if kind == order.DOTA_UNIT_ORDER_MOVE_TO_POSITION or kind == order.DOTA_UNIT_ORDER_MOVE_TO_TARGET
        or kind == order.DOTA_UNIT_ORDER_ATTACK_MOVE or tag == "mcl_blink"
        or tag == "mcl_dodge_blink" or tag == "mcl_dodge_force" then return true end
    local name = a and Ability.GetName(a)
    return name == K.TP or (name == K.POOF and target ~= u)
end

local function issue(u, kind, target, point, a, tag)
    if Unit.teleporting(u) then return false end
    if Rescue.coil_blocks(u, kind, target, a, tag) then return false end
    local emergency = Orders.emergency_orders[tag]
    if yielding(u, emergency) then return false end
    if tag == "mcl_dig" or tag == "mcl_dodge_dig" then
        local r = record(u)
        if r and r.escape_cast and r.escape_cast.saving then return false end
        if r and S.wg_audit then r.dig_issued = GlobalVars.GetCurTime() end
    end
    Player.PrepareUnitOrders(
        S.player,
        kind,
        target,
        point or Vector(0, 0, 0),
        a,
        passed,
        u,
        false,
        false,
        false,
        true,
        tag,
        false
    )
    if S.wg_audit and (tag == "mcl_dig" or tag == "mcl_dodge_dig") then
        local r = record(u)
        if r then
            Windguild.event(
                r,
                "order",
                string.format(
                    "tag=%s hp=%.0f urgent=%s rate=%.1f incoming=%.1f",
                    tag,
                    Entity.GetHealth(u),
                    tostring(Windguild.urgent(r)),
                    Rescue.dig_rate(r, r.hp),
                    r.forecast and r.forecast.soon or 0
                )
            )
        end
    end
    if S.farm_worker == u and u ~= S.main then
        local worker = record(u)
        if worker then worker.auto_farm = true end
    elseif Farm.player_orders[tag] then
        local worker = record(u)
        if worker then Farm.release_guard(worker) end
    end
    if emergency then S.last_emergency = { tag = tag, unit = u } end
    trace_order(u, "openai_five", kind, a, tag, nil, target, point)
    return true
end
function Orders.remember_teleport(r, ability, point, now)
    if not r then return end
    r.tp_pending = now + 0.40
    r.teleport_order = point and { ability = ability, point = point, issued_at = now } or nil
end
local function cast(u, a, kind, target, point, tag, item, claim)
    if not free(u, claim, Orders.emergency_orders[tag]) or not castable(u, a, item) then return false end
    if
        state(u, M.MODIFIER_STATE_ROOTED)
        and (Ability.GetBehavior(a) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_ROOT_DISABLES) ~= 0
    then
        return false
    end
    if not issue(u, kind, target, point, a, tag) then return false end
    local r = record(u)
    r.until_at = S.now + math.max(0.16, (Ability.GetCastPoint(a, true) or 0) + 0.08)
    r.last_order = nil
    if tag == "mcl_dig" or tag == "mcl_dodge_dig" then
        r.dig_pending = r.until_at + math.min(0.25, math.max(0, NetChannel.GetAvgLatency() or 0) + 0.09)
    end
    if tag == "mcl_escape" or tag == "mcl_tp_home" then
        hold_for_recovery(u, ui.save_poof_hp:Get())
        if tag == "mcl_tp_home" then
            r.fountain_return = S.now + 12
            Orders.remember_teleport(r, a, point, S.now)
        end
    elseif tag == "mcl_dig" or (tag == "mcl_dodge_dig" and ui.smart:Get() and ui.safe_combo:Get()
        and Unit.hp_pct(u) < math.max(70, ui.save_dig_hp:Get() + 12)) then
        hold_for_recovery(u, ui.save_dig_hp:Get())
        if r.recover_hold then r.dig_rejoin = true end
    end
    return true
end
local function learned_talent(name)
    local talent = NPC.GetAbility(S.main, name)
    return talent and Ability.GetLevel(talent) > 0
end
local function poof_time(a)
    local value = special(a, "cast_duration")
    local cp = a and Ability.GetCastPoint(a, true) or 0
    local duration = value > 0 and value or 1.5
    if learned_talent("special_bonus_unique_meepo_poof_cast_point") then duration = math.min(duration, 0.75) end
    return cp > 0 and math.min(cp, duration) or duration
end
function Rescue.poof_landing(u, dest, a, remaining)
    local teleport = NPC.GetModifier(dest, K.MOD_TP[1]) or NPC.GetModifier(dest, K.MOD_TP[3])
    if not teleport then
        if NPC.HasModifier(dest, K.MOD_TP[2]) or Unit.teleporting(dest) then return end
        if not remaining and u ~= dest then
            local r = record(dest)
            local jump = r and r.combat_poof
            if r and (r.escape_cast or (jump and jump.dest ~= dest)) then return end
        end
        return pos(dest)
    end

    a = a or NPC.GetAbility(u, K.POOF)
    if not a then return end
    local started = Modifier.GetCreationTime(teleport)
    local ends = Modifier.GetDieTime(teleport) or 0
    if ends <= S.now and started then ends = started + (Modifier.GetDuration(teleport) or 0) end
    local left = ends - S.now
    if left <= 0 then return end

    local duration, margin = remaining or poof_time(a), 0.15
    local delay = 0
    if not remaining then
        delay = math.max(0, NetChannel.GetAvgLatency() or 0) + math.max(0, NPC.GetTimeToFace(u, dest) or 0)
    end
    if left > duration + delay + margin then return pos(dest) end
    if left >= duration - margin then return end

    local r = record(dest)
    local tp = r and r.teleport_order
    if tp and started and started >= tp.issued_at and started <= tp.issued_at + 0.75 then
        local ability = Modifier.GetAbility(teleport)
        if not ability or ability == tp.ability then return tp.point end
    end
end
local function poof_damage(a)
    local damage = special(a, "poof_damage")
    local rank = math.max(1, math.min(4, Ability.GetLevel(a)))
    local base = 50 + (rank - 1) * 30
    if damage <= 0 then damage = base end
    if damage == base and learned_talent("special_bonus_unique_meepo_2") then return damage + 40 end
    return damage
end
local poof_feedback =
    { mcl_prepoof = true, mcl_join = true, mcl_damage = true, mcl_manual_poof = true, mcl_escape = true }
function Rescue.ward_danger(point)
    if not point then return true end
    for _, ward in pairs(S.wards or EMPTY) do
        if alive(ward) and not Entity.IsDormant(ward) and NPC.IsVisible(ward)
            and distance(point, pos(ward)) <= math.max(650, NPC.GetAttackRange(ward)) + 100 then
            return true
        end
    end
    return false
end
function Rescue.escape_delay(r)
    if not Humanizer or type(Humanizer.GetOrderQueue) ~= "function" then return 0 end
    if r and r.poof_delay_at and S.now - r.poof_delay_at <= 30 then return r.poof_delay end
    return 0.40
end
function Rescue.poof_queued(u, a)
    if not Humanizer or type(Humanizer.GetOrderQueue) ~= "function" then return false end
    local queue = Humanizer.GetOrderQueue()
    if type(queue) ~= "table" then return false end
    for _, entry in ipairs(queue) do
        if entry.player == S.player and entry.abilityIndex == Entity.GetIndex(a)
            and (not entry.unit or entry.unit == u) then return true end
    end
    return false
end
function Rescue.refresh_arrivals()
    for _, r in pairs(S.records) do r.incoming_until = nil end
    for _, r in pairs(S.records) do
        local cast = r.escape_cast
        local dest = cast and cast.dest and record(cast.dest)
        if dest then
            dest.incoming_until = math.max(dest.incoming_until or -math.huge, cast.held_until, S.now + 0.08)
        end
    end
end
function Rescue.update_escape_cast(u, r)
    local cast = r.escape_cast
    local a = cast.ability
    if not Entity.IsEntity(a) then
        r.escape_cast, r.poof_watch = nil, nil
        if r.until_at == cast.held_until then r.until_at = S.now end
        return
    end
    if Ability.IsInAbilityPhase(a) or Ability.IsChannelling(a) then
        if not cast.started and cast.saving and cast.issued_at then
            local elapsed = S.now - cast.issued_at
            r.poof_delay = math.min(0.50, math.max(0, elapsed - cast.turn))
            r.poof_delay_at = S.now
            local finish = S.now + poof_time(a) + 0.08
            if r.until_at == cast.held_until then r.until_at = finish end
            cast.held_until, r.poof_watch = finish, finish
        end
        cast.started = true
        return
    end
    if Ability.GetCooldown(a) > 0 then
        r.escape_cast, r.poof_watch, r.shard_retry_until, r.escape_interrupted = nil, nil, nil, nil
        return
    end
    if not cast.started and commandable(u) then
        if cast.saving and S.now < cast.queue_limit and Rescue.poof_queued(u, a) then
            cast.start_by = math.min(cast.queue_limit, math.max(cast.start_by, S.now + 0.20))
        end
        if S.now < cast.start_by then return end
    end
    if cast.saving and not manually_controlled(r) then
        if NPC.IsSilenced(u) then r.silence_retry = S.now + 1.25 end
        if cast.started and (not commandable(u) or NPC.IsSilenced(u)) then
            r.escape_interrupted = S.now
        end
        r.shard_retry_until = S.now + 0.45
        r.rescue_lock = nil
    end
    if r.until_at == cast.held_until then r.until_at = S.now end
    r.escape_cast, r.poof_watch = nil, nil
end
function Rescue.stable_destination(dest)
    local r = record(dest)
    return r and not r.chrono_frozen and not r.carry and not r.escape_cast
        and not r.combat_poof and not r.precast and not (S.blink and S.blink.caster == dest)
end
function Rescue.returning_home(u)
    local r = record(u)
    return r and (r.healing or r.manual_home or r.recover_hp
        or (S.fountain_recovery and S.fountain_recovery.unit == u))
end
function Rescue.home_landing(u, point)
    if not point or not S.fountain then return false end
    local remaining = distance(point, S.fountain)
    return remaining <= 750 and remaining < distance(pos(u), S.fountain)
end
local function prepare_poof(u, dest, tag, notify, last_chance)
    local a = NPC.GetAbility(u, K.POOF)
    if not a or absent(dest) then return false end
    if (tag == "mcl_escape" or tag == "mcl_farm_escape") and not Rescue.stable_destination(dest) then return false end
    local home_only = dest ~= u and Rescue.returning_home(u)
    if home_only then
        local landing = Rescue.poof_landing(u, dest, a)
        if not Rescue.home_landing(u, landing) then return false end
    end
    local feedback = notify and poof_feedback[tag]
    if tag == "mcl_anchor_swap" and Rescue.ward_danger(Rescue.poof_landing(u, dest, a)) then return false end
    if
        tag == "mcl_farm_escape" or ((tag == "mcl_leave_fountain" or tag == "mcl_farm_travel_poof") and ui.smart:Get())
    then
        local landing = Rescue.poof_landing(u, dest, a)
        if not landing or Rescue.ward_danger(landing) then return false end
        if ui.smart:Get() and (
            Farm.gank_near(landing)
            or not Rescue.safe_arrival(u, landing, poof_time(a))
            or not Rescue.poof_window(u, a, Unit.hp_pct(u))
        ) then
            return false
        end
    end
    if tag == "mcl_escape" and Rescue.dig_busy(u, record(u)) then return false end
    if tag == "mcl_escape" and not commandable(u) then
        local reason = NPC.HasModifier(u, K.MOD_DUEL) and "mc_reason_poof_duel" or "mc_reason_poof_control"
        if notify then report_block(u, reason) end
        return false
    end
    if state(u, M.MODIFIER_STATE_ROOTED) then
        if feedback then report_block(u, "mc_reason_poof_root") end
        return false
    end
    if Ability.GetAltCastState(a) then
        if feedback then report_block(u, "mc_reason_poof_alt") end
        if notify and not S.alt_warned then
            S.alt_warned = true
            Render.CenteredNotification(L("mc_alt_hint"), 2.5)
        end
        return false
    end
    local escape_point
    if tag == "mcl_escape" then
        escape_point = Rescue.poof_landing(u, dest, a)
        local reason
        if not escape_point then
            reason = "unresolved"
        elseif not safe(escape_point, 900) or Rescue.ward_danger(escape_point)
            or Farm.gank_near(escape_point) or not Rescue.safe_arrival(u, escape_point, poof_time(a)) then
            reason = "unsafe_landing"
        elseif not Rescue.poof_window(u, a, Unit.hp_pct(u), nil, last_chance, dest) then
            reason = last_chance and "incoming_control" or "cast_risk"
        end
        if reason then
            if notify and ui.rescue_trace:Get() then
                Trace.rescue_change(
                    u,
                    "escape_landing",
                    reason .. "/" .. index(dest),
                    string.format("reason=%s target=%d", reason, index(dest))
                )
            end
            return false
        end
    end
    return a, escape_point
end
local function report_poof_block(u, a)
    if Ability.GetLevel(a) <= 0 or Ability.IsHidden(a) or Ability.GetCooldown(a) > 0 then return end
    local missing = math.ceil(Ability.GetManaCost(a) - NPC.GetMana(u))
    if NPC.IsSilenced(u) then
        report_block(u, "mc_reason_poof_silence")
    elseif missing > 0 then
        report_block(u, "mc_reason_poof_mana", missing)
    end
end
local function send_poof(u, dest, tag, a, escape_point)
    local feedback = poof_feedback[tag]
    if not cast(u, a, order.DOTA_UNIT_ORDER_CAST_TARGET, dest, nil, tag) then
        if feedback and free(u) then report_poof_block(u, a) end
        return false
    end
    local rec = record(u)
    if not rec then return true end
    rec.until_at = S.now + poof_time(a) + 0.08
    if tag == "mcl_escape" or tag == "mcl_farm_escape" then
        local turn = math.min(0.45, NPC.GetTimeToFace(u, dest) or 0)
        local grace = 0.16 + turn + math.min(0.3, NetChannel.GetAvgLatency() or 0)
        if tag == "mcl_escape" then
            local delay = Rescue.escape_delay(rec)
            if delay > 0 then grace = math.max(grace, turn + math.max(0.46, delay + 0.12)) end
            rec.shard_retry_until = nil
        end
        rec.hex_escape, rec.silence_retry = nil, nil
        rec.poof_watch = tag == "mcl_escape" and rec.until_at or nil
        rec.escape_cast = {
            ability = a, held_until = rec.until_at, start_by = S.now + grace, saving = tag == "mcl_escape",
            issued_at = S.now, turn = turn, queue_limit = S.now + turn + 0.75,
        }
        local receiver = record(dest)
        if receiver then
            rec.escape_cast.dest = dest
            receiver.incoming_until = math.max(receiver.incoming_until or -math.huge, rec.until_at)
        end
    end
    if u ~= dest and Unit.is_anchor(dest) then
        S.anchor_arrival = math.max(S.anchor_arrival or -math.huge, rec.until_at + 0.12)
    end
    if tag == "mcl_escape" and Rescue.guard_shard then Rescue.guard_shard() end
    if escape_point and S.fountain and distance(escape_point, S.fountain) <= 750 then
        rec.fountain_return = S.now + 12
    end
    return true
end
local function poof(u, dest, tag)
    local a, landing = prepare_poof(u, dest, tag, true)
    if not a then return false end
    return send_poof(u, dest, tag, a, landing)
end
function Orders.leave_spawn(u, r)
    if not r.spawn_guard then return false end
    if not alive(u) or S.now < (r.spawn_retry or -math.huge) or S.now < r.until_at then return true end
    if not NPC.HasModifier(u, "modifier_fountain_invulnerability") then
        r.spawn_guard, r.spawn_retry = nil, nil
        return false
    end
    if
        not S.fountain
        or Unit.is_saving(u, S.now)
        or Unit.is_anchor(u)
        or r.carry
        or busy(u)
        or NPC.HasModifier(u, K.MOD_DIG)
        or NPC.HasModifier(u, K.MOD_DUEL)
        or Unit.taunt_mod(u)
    then
        return true
    end
    local here = pos(u)
    if distance(here, S.fountain) > 1600 or not safe(here, 1400) then return true end
    local step = offset(here, Vector(0, 0, here.z), 180)
    if issue(u, order.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, step, nil, "mcl_leave_spawn") then
        r.spawn_retry, r.until_at = S.now + 1.0, S.now + 0.12
        r.last_order, r.destination = "mcl_leave_spawn", step
        S.next_world = S.now
        S.next_farm = S.now + 0.14
    end
    return true
end
local function move(u, point, tag)
    if not point or not free(u, nil, Orders.emergency_orders[tag]) or state(u, M.MODIFIER_STATE_ROOTED) then
        return false
    end
    local r = record(u)
    local block = tag == "mcl_bodyblock" or tag == "mcl_wave_step"
    local wave = tag == "mcl_wave_step"
    local tol = wave and 28 or block and 36 or 100
    if
        r.last_order == tag
        and r.destination
        and distance(r.destination, point) < tol
        and S.now < r.repeat_at
        and NPC.IsRunning(u)
    then
        return false
    end
    if not issue(u, order.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, point, nil, tag) then return false end
    r.last_order, r.destination, r.repeat_at, r.until_at =
        tag, point, S.now + (block and 0.16 or 0.9), S.now + (wave and 0.05 or block and 0.08 or 0.14)
    return true
end
local function attack(u, target, tag)
    if not alive(target) or not free(u) or state(u, M.MODIFIER_STATE_DISARMED) then return false end
    local r = record(u)
    if
        r.last_order == tag
        and r.last_target == target
        and (
            NPC.IsAttacking(u)
            or (
                S.now < (r.repeat_at or -math.huge)
                and (NPC.IsRunning(u) or S.now < (r.attack_at or -math.huge) + 0.20)
            )
        )
    then
        return false
    end
    if not issue(u, order.DOTA_UNIT_ORDER_ATTACK_TARGET, target, nil, nil, tag) then return false end
    r.last_order, r.last_target, r.repeat_at, r.until_at, r.attack_at = tag, target, S.now + 0.75, S.now + 0.12, S.now
    return true
end
function Orders.hit_run(u, target)
    local r = record(u)
    if not r or not alive(target) then return false end
    if NPC.IsAttacking(u) then
        r.was_attacking = true
        return false
    end
    if r.was_attacking then
        r.was_attacking = false
        r.step_until = S.now + 0.18
    end
    if not r.step_until or S.now >= r.step_until then return false end
    local back = NPC.GetAttackRange(u) > 220 and 50 or 120
    return move(u, offset(pos(u), pos(target), -back), "mcl_hit_run")
end
local function enabled_item(u, name, require_menu)
    if require_menu and not ui.items:Get(name) then return nil end
    local a = NPC.GetItem(u, name, true)
    return castable(u, a, true) and a or nil
end
function Unit.get_blink(u, include_cooldown)
    for _, name in ipairs(K.BLINKS) do
        local a = NPC.GetItem(u, name, true)
        if a and Item.IsItemEnabled(a) and (include_cooldown or (ui.items:Get(name) and castable(u, a, true))) then
            return a
        end
    end
end
local function select_units(units, add)
    local first = true
    for _, u in ipairs(units) do
        if alive(u) and not absent(u) then
            if first and not add then Player.ClearSelectedUnits(S.player) end
            Player.AddSelectedUnit(S.player, u)
            first = false
        end
    end
end
function Unit.weakest()
    local unit, lowest, slot, live = nil, math.huge, nil, 0
    for i, u in ipairs(S.units) do
        if alive(u) then
            live = live + 1
            local hp = math.min(100, Unit.hp_pct(u))
            if hp < lowest and not absent(u) then
                unit, lowest, slot = u, hp, i
            end
        end
    end
    return unit, lowest, slot, live
end
function Rescue.resting_destination(u, point)
    if not point or not ui.smart:Get() or not safe(point, 1450) then return false end
    local r = record(u)
    if not r or not (r.recover_hp or r.recover_hold or distance(point, S.fountain) <= 1000)
        or Unit.teleporting(u) or (r.hurt and S.now - r.hurt < 0.65)
        or (r.burst_eta and r.burst_eta <= 2) then return false end
    local f = r.forecast
    return not f or (f.loss <= 0 and f.soon <= 0 and (f.mirror_arrival or 0) <= 0)
end

local function retreat_destination(u, toward_home, clearance, exclude)
    local best, landing, score
    local here = pos(u)
    local home_only = Rescue.returning_home(u)
    local duration = ui.smart:Get() and #S.dodge_zones > 0 and poof_time(NPC.GetAbility(u, K.POOF)) or 0
    for _, other in ipairs(S.units) do
        if other ~= u and other ~= exclude and not absent(other) and Rescue.stable_destination(other) then
            local p = Rescue.poof_landing(u, other)
            local d = p and distance(here, p) or 0
            if d >= 400 and (Unit.hp_pct(other) >= 38 or (toward_home and not clearance and Rescue.resting_destination(other, p)))
                and (not home_only or Rescue.home_landing(u, p))
                and (not clearance or not Farm.unsafe_area(p)) and safe(p, clearance or 900)
                and not Rescue.ward_danger(p) and not Farm.gank_near(p) and Rescue.safe_arrival(u, p, duration) then
                local value = toward_home and -distance(p, S.fountain) or d
                if toward_home and not clearance and ui.smart:Get() then
                    local gap = 2200
                    for _, enemy in pairs(S.memory or {}) do
                        gap = math.min(gap, distance(p, enemy.pos))
                    end
                    value = value - (2200 - gap) * 2
                end
                if distance(p, S.fountain) <= 1000 then value = value + 50000 end
                if not best or value > score then
                    best, landing, score = other, p, value
                end
            end
        end
    end
    return best, landing
end

Panel.capture_reasons = {
    unsafe_cast = "mc_capture_unsafe_poof",
    attacks_have_higher_dps = "mc_capture_dps",
    target_outside_impact = "mc_capture_poof_range",
    out_of_range = "mc_capture_net_range",
    waiting_for_control = "mc_capture_net_chain",
    in_flight = "mc_capture_net_flight",
    no_free_meepo = "mc_capture_net_unavailable",
    net_unavailable = "mc_capture_net_unavailable",
    target_immune = "mc_capture_target_immune",
    no_target = "mc_capture_no_target",
    reserved_for_net = "mc_capture_net_next",
    reserved_for_escape = "mc_capture_reserve_poof",
}
local function trace_combo_spell(spell, reason, detail, unit)
    if ui.capture:Get() then
        local label = Panel.capture_reasons[reason]
        local r = record(unit)
        if r then
            r.capture_decision = label and { key = label, until_at = S.now + 1.1 } or nil
        elseif spell == "Earthbind" then
            S.capture_net = label and { key = label, until_at = S.now + 1.1 } or nil
        end
    end
    if not ui.order_trace:Get() then return end
    S.combo_spell_trace = S.combo_spell_trace or {}
    local key = spell .. ":" .. reason
    if reason == "finish_damage" and unit then key = key .. ":" .. index(unit) end
    local last = S.combo_spell_trace[key]
    if last and S.now < last + 1 then return end
    S.combo_spell_trace[key] = S.now
    Log.Write(string.format("[OpenAI Five] %.2f %s %s%s", S.now, spell, reason, detail or ""))
end

Orders.channel_times = {
    twin_gate_portal_warp = 4, stone_of_recall_teleport = 5, drow_ranger_multishot = 1.75,
    tiny_tree_channel = 2.5, windrunner_powershot = 1, lion_mana_drain = 5.1,
    shadow_shaman_shackles = {2.4, 3, 3.6, 4.2}, witch_doctor_death_ward = 8,
    enigma_black_hole = 4, warlock_upheaval = {10, 12, 14, 16},
    templar_assassin_hidden_gates = 3, templar_assassin_trap_teleport = 2,
    clinkz_burning_barrage = 2, naga_siren_reel_in = 5, keeper_of_the_light_illuminate = 3,
    elder_titan_echo_stomp = 1.3, abyssal_underlord_portal_warp = 3.5,
    monkey_king_primal_spring = 1.75, dawnbreaker_solar_guardian = 1.7,
    ringmaster_tame_the_beasts = 1,
}

function Orders.channel_left(enemy)
    local ability = NPC.GetChannellingAbility(enemy)
    if not ability or not Ability.IsChannelling(ability) then return 0 end
    local started = Ability.GetChannelStartTime(ability)
    if not started or started > S.now + 0.15 then return end
    local duration = special(ability, "AbilityChannelTime")
    if duration <= 0 then
        duration = Orders.channel_times[Ability.GetName(ability)]
        if type(duration) == "table" then duration = duration[Ability.GetLevel(ability)] end
    end
    if duration and duration > 0 then return math.max(0, started + duration - S.now) end
end

function Orders.net_hit(u, modifier, refresh)
    local pending = S.net_flights[index(u)]
    if not pending or pending.target ~= u or pending.hit or pending.cancelled then return end
    local ability = Modifier.GetAbility(modifier)
    if ability ~= pending.skill then return end
    local flags = Modifier.GetState(modifier) or 0
    if (flags & (1 << M.MODIFIER_STATE_ROOTED)) == 0 then return end
    local expires = Modifier.GetDieTime(modifier)
    if not expires or expires <= S.now then return end
    local now = GameRules.GetGameTime()
    if refresh and (now < pending.expected - 0.18 or now > pending.arrival
        or expires <= pending.previous_until + 0.01 or Modifier.GetCaster(modifier) ~= pending.caster) then return end
    if S.control_unit == u then S.control_unit = nil end
    if pending.combo_eta then
        local error_time = GameRules.GetGameTime() - pending.combo_eta
        if math.abs(error_time) <= 0.30 then
            S.net_bias = math.max(0, math.min(0.13, (S.net_bias or 0) + error_time * 0.35))
        end
    end
    if not pending.hit and pending.stats then pending.stats.hits = pending.stats.hits + 1 end
    pending.hit = true
    pending.confirm_until = S.now + 0.10
    pending.arrival = math.max(pending.arrival, expires)
    if pending.event then
        pending.event.hit_at = now
        pending.event.confirmed_by = refresh and "refresh" or "create"
    end
end
function Orders.net_overlap()
    if not S.now or not S.net_delay_until or S.now >= S.net_delay_until then return 0.30 end
    return 0.12 + (S.net_delay or 0)
end
function Orders.net_in_flight(enemy)
    local pending = enemy and S.net_flights[index(enemy)]
    if pending and pending.target == enemy and not pending.hit and not pending.cancelled
        and not pending.launched and Entity.IsEntity(pending.skill) and pending.release
        and pending.arrival and S.now < pending.arrival and Ability.GetCooldown(pending.skill) > 0 then
        pending.launched = true
        S.net_delay = math.min(0.25, math.max(0, S.now - pending.release))
        S.net_delay_until = S.now + 4
    end
    if pending and pending.target == enemy and pending.hit then
        if state(enemy, M.MODIFIER_STATE_ROOTED) then return false end
        if S.now < pending.confirm_until then return true end
        S.net_flights[index(enemy)] = nil
        return false
    end
    return pending
        and pending.target == enemy
        and pending.arrival > S.now
        and (
            (not pending.cancelled and S.now < pending.start_by)
            or (
                Entity.IsEntity(pending.skill)
                and (Ability.IsInAbilityPhase(pending.skill) or Ability.GetCooldown(pending.skill) > 0)
            )
        )
end
function Orders.net_direction(enemy, point, adaptive)
    if not NPC.IsRunning(enemy) or NPC.IsChannellingAbility(enemy) then return end
    local rotation = Entity.GetRotation(enemy)
    if not rotation then return end
    local forward = rotation:GetForward()
    local speed = NPC.GetMoveSpeed(enemy)
    local sample = S.memory[index(enemy)]
    local turning = NPC.IsTurning(enemy)
    local steady = false
    if sample and sample.u == enemy and sample.previous then
        local dt = S.now - sample.previous_at
        if dt >= 0.035 and dt <= 0.26 then
            local dx, dy = point.x - sample.previous.x, point.y - sample.previous.y
            local moved = math.sqrt(dx * dx + dy * dy)
            local expected = speed * dt
            if adaptive and ui.safe_combo:Get() and moved < expected * 0.25 then return end
            if turning and moved >= 8 and moved >= expected * 0.45 and moved <= expected * 1.35 then
                local alignment = (dx * forward.x + dy * forward.y) / moved
                if alignment < 0.15 then return end
                return Vector(dx / moved, dy / moved, 0), math.min(speed, moved / dt) * 0.45, false
            end
            steady = moved >= 8 and moved >= expected * 0.65 and moved <= expected * 1.35
                and dx * forward.x + dy * forward.y >= moved * 0.96
            if steady and adaptive and ui.safe_combo:Get() then
                local direction = Vector(dx / moved, dy / moved, 0)
                local measured = math.min(speed, moved / dt)
                return direction, (speed + measured) * 0.5, true
            end
        end
    end
    if turning then return end
    return forward, speed, steady
end

function Orders.net_aim(u, origin, point, range, speed, delay, locked, radius, forward, pace, steady)
    local aim = point
    local d = distance(origin, aim)
    local windup
    local margin = math.max(0, radius - 25)
    for step = 1, 8 do
        windup = delay + math.min(0.45, math.max(0, NPC.GetTimeToFacePosition(u, aim) or 0))
        local travel = windup + math.min(d, range) / speed
        local lead = forward and pace * math.max(0, travel - locked) or 0
        if not steady and radius > 0 then lead = math.min(lead, math.max(0, radius - 20)) end
        local target = lead > 0 and point + forward * lead or point
        local length = distance(origin, target)
        local next_aim = length > range and offset(origin, target, range) or target
        if step == 8 or distance(aim, next_aim) < 1 then
            if length > range + margin then return next_aim, math.huge, windup end
            return next_aim, math.min(length, range), windup
        end
        aim, d = next_aim, math.min(length, range)
    end
end

function Orders.refine_net(u, enemy, point, aim, forward, pace, speed, range, radius, windup, eta)
    local helpers = LIB_HEROES_DATA and LIB_HEROES_DATA.helpers
    if not helpers or type(helpers.predict_pos) ~= "function" or radius <= 0 then return aim end
    local origin = pos(u)
    if distance(origin, aim) >= range - 1 then return aim end
    local predicted = helpers.predict_pos(
        u, enemy, eta, windup, speed, pace, false, origin, forward, point, false, false
    )
    if type(predicted) ~= "userdata" and type(predicted) ~= "table" then return aim end
    if type(predicted.x) ~= "number" or type(predicted.y) ~= "number" then return aim end
    local gap = distance(aim, predicted)
    if not (gap >= 1 and gap <= radius * 0.5) then return aim end
    local adjusted = offset(aim, predicted, gap * 0.3)
    if distance(origin, adjusted) > range then return aim end
    return adjusted
end

function Orders.send_net(u, ability, aim, tag, enemy, start_delay)
    local r = record(u)
    if not r then return false end
    if ui.cast_guard:Get() then
        r.net_intent = {
            ability = ability, point = aim, tag = tag, target = enemy,
            expires = S.now + math.max(0.40, start_delay),
        }
    end
    if cast(u, ability, order.DOTA_UNIT_ORDER_CAST_POSITION, nil, aim, tag) then return true end
    r.net_intent = nil
    return false
end
local function net_at(units, enemy, point, tag, chain, deadline, fog_target)
    local combo = tag == "mcl_combo_net"
    if not point or (enemy and immune(enemy)) then
        if combo then trace_combo_spell("Earthbind", "target_immune") end
        return false
    end
    local best, skill, aim, shortest, cast_start, best_score, best_speed, best_range, best_delay
    local tracked = enemy or fog_target
    local id = tracked and index(tracked)
    local in_flight = Orders.net_in_flight(tracked)
    if in_flight and not combo then return false end
    local next_caster, next_travel, alternate_caster, alternate_travel
    local available, ready, in_range = 0, 0, 0
    local locked = enemy and control(enemy) or 0
    if enemy and not deadline then
        local teleport = remaining(enemy, K.MOD_TP)
        if teleport > 0 then deadline = teleport end
    end
    local forward, pace, steady
    if enemy then
        point = pos(enemy)
        if not deadline then forward, pace, steady = Orders.net_direction(enemy, point, combo) end
    elseif fog_target then
        local sample = S.memory[id]
        if sample and sample.u == fog_target and sample.previous and S.now - sample.at <= 0.35 then
            local dt = sample.at - sample.previous_at
            local moved = distance(sample.pos, sample.previous)
            if dt >= 0.06 and dt <= 0.20 and moved >= 8 and moved <= dt * 600 then
                forward = Vector((sample.pos.x - sample.previous.x) / moved, (sample.pos.y - sample.previous.y) / moved, 0)
                pace = moved / dt * 0.65
                locked = -math.max(0, S.now - sample.at)
            end
        end
    end
    local automatic = tag == "mcl_tp_net" or tag == "mcl_channel_net" or tag == "mcl_anti_net"
    for _, u in ipairs(units) do
        local r = record(u)
        local reserved = (automatic or tag == "mcl_save_net" or tag == "mcl_farm_net")
            and ((S.blink and S.blink.caster == u) or not r or r.manual > S.now or manually_controlled(r))
        if
            not reserved
            and not ((automatic or tag == "mcl_save_net" or tag == "mcl_farm_net") and r.shard_guard == S.now)
            and not Unit.is_anchor(u)
            and (tag == "mcl_save_net" or not Unit.is_saving(u, S.now))
            and free(u, nil, Orders.emergency_orders[tag])
        then
            available = available + 1
            local net = NPC.GetAbility(u, K.NET)
            if castable(u, net) and Ability.GetLevel(net) > 0 then
                ready = ready + 1
                local origin = pos(u)
                local range = reach(u, net)
                local cp = Ability.GetCastPoint(net, true) or 0
                local speed = special(net, "speed")
                if speed <= 0 then speed = Windguild.number("GetLinearProjectileSpeed", net, 6000) end
                if speed <= 0 then speed = 1200 end
                local delay = cp + math.min(0.25, math.max(0, NetChannel.GetAvgLatency() or 0))
                if combo and ui.safe_combo:Get() then delay = delay + (S.net_bias or 0) end
                local predicted, d, windup
                if enemy or fog_target then
                    local radius = special(net, "radius")
                    if radius <= 0 then radius = Windguild.number("GetAOERadius", net, 1000) end
                    predicted, d, windup = Orders.net_aim(
                        u, origin, point, range, speed, delay, locked, radius, forward, pace, steady
                    )
                else
                    predicted, d = point, distance(origin, point)
                    windup = delay + math.min(0.45, NPC.GetTimeToFacePosition(u, point) or 0)
                end
                local fly = windup + d / speed
                if d <= range then in_range = in_range + 1 end
                if d <= range and (not deadline or fly + 0.06 < deadline) then
                    if combo then
                        if not next_travel or fly < next_travel then
                            alternate_caster, alternate_travel = next_caster, next_travel
                            next_caster, next_travel = u, fly
                        elseif not alternate_travel or fly < alternate_travel then
                            alternate_caster, alternate_travel = u, fly
                        end
                    end
                    local waiting = (chain or (id and S.net_flights[id] and S.net_flights[id].hit))
                        and locked > fly + Orders.net_overlap()
                    if not in_flight and not waiting then
                        local score = tag == "mcl_cursor_net" and d or fly
                        if not best_score or score < best_score then
                            best, skill, aim, shortest, cast_start = u, net, predicted, fly, windup + 0.1
                            best_score = score
                            best_speed, best_range, best_delay = speed, range, delay
                        end
                    end
                end
            end
        end
    end
    if best and combo and enemy and steady and locked == 0 and ui.safe_combo:Get() and ui.wg:Get() then
        aim = Orders.refine_net(
            best, enemy, point, aim, forward, pace, best_speed, best_range, special(skill, "radius"),
            cast_start - 0.1, shortest
        )
        local turn = NPC.GetTimeToFacePosition(best, aim) or 0
        local windup = best_delay + math.min(0.45, math.max(0, turn))
        cast_start, shortest = windup + 0.1, windup + distance(pos(best), aim) / best_speed
    end
    if best and Orders.send_net(best, skill, aim, tag, enemy, cast_start) then
        if id then
            local flight = {
                target = tracked, skill = skill, release = S.now + cast_start - 0.1,
                start_by = S.now + cast_start, arrival = S.now + shortest + 0.16,
            }
            flight.caster, flight.expected, flight.previous_until = best, S.now + shortest, S.now
            if enemy and locked > 0 then
                for _, mod in ipairs(NPC.GetModifiers(enemy) or EMPTY) do
                    if Modifier.GetAbility(mod) == skill then
                        flight.previous_until = math.max(flight.previous_until, Modifier.GetDieTime(mod) or 0)
                    end
                end
            end
            if combo and enemy and ui.safe_combo:Get() then flight.combo_eta = S.now + shortest end
            local caster = record(best)
            if caster then
                local slot = caster.slot
                for i = #Settings.net_stats + 1, slot do
                    Settings.net_stats[i] = { hits = 0, orders = 0 }
                end
                local stats = Settings.net_stats[slot]
                stats.orders = stats.orders + 1
                flight.stats = stats
            end
            S.net_flights[id] = flight
            if combo and enemy then S.entry_net = flight end
            if ui.order_trace:Get() then
                S.net_events = S.net_events or {}
                if #S.net_events >= 32 then table.remove(S.net_events, 1) end
                flight.event = {
                    at = S.now, caster = index(best), target = id, tag = tag,
                    x = aim.x, y = aim.y, expected_at = S.now + shortest,
                }
                S.net_events[#S.net_events + 1] = flight.event
            end
        end
        if combo and (ui.order_trace:Get() or ui.capture:Get()) then
            trace_combo_spell(
                "Earthbind",
                "order_sent",
                string.format(
                    " caster=%d distance=%.0f to_enemy=%.0f radius=%.0f",
                    index(best),
                    distance(pos(best), aim),
                    enemy and distance(aim, pos(enemy)) or -1,
                    special(skill, "radius")
                )
            )
        end
        if next_caster == best then next_caster, next_travel = alternate_caster, alternate_travel end
        return true, next_caster, next_travel
    end
    if combo and (ui.order_trace:Get() or ui.capture:Get()) then
        local reason = "waiting_for_control"
        if in_flight then
            reason = "in_flight"
        elseif best then
            reason = "order_blocked"
        elseif available == 0 then
            reason = "no_free_meepo"
        elseif ready == 0 then
            reason = "net_unavailable"
        elseif in_range == 0 then
            reason = "out_of_range"
        elseif deadline then
            reason = "teleport_deadline"
        end
        trace_combo_spell(
            "Earthbind",
            reason,
            string.format(" participants=%d free=%d ready=%d in_range=%d", #units, available, ready, in_range)
        )
    end
    return false, next_caster, next_travel
end
local function fling_lead(u, fling, target, point)
    point = point or pos(target)
    local speed = fling and special(fling, "fling_movespeed") or 0
    if speed <= 0 then speed = 1000 end
    local cp = fling and Ability.GetCastPoint(fling, true)
    return (cp and cp > 0 and cp or 0.2)
        + distance(pos(u), point) / speed
        + math.min(0.45, NPC.GetTimeToFacePosition(u, point) or 0)
        + math.min(0.25, NetChannel.GetAvgLatency() or 0)
end

function Rescue.dig_busy(u, r)
    if (r.dig_pending or -math.huge) > S.now then return true end
    local dig = NPC.GetAbility(u, K.DIG)
    return dig and (Ability.IsInAbilityPhase(dig) or Ability.IsChannelling(dig))
end
local function pickup(carrier, passenger, mode, target)
    local tag = mode == "save" and "mcl_save_pickup" or "mcl_pickup"
    local driver, rider = record(carrier), record(passenger)
    if
        not driver
        or not rider
        or carrier == passenger
        or Unit.is_anchor(carrier)
        or not free(carrier, nil, Orders.emergency_orders[tag])
        or absent(passenger)
        or Unit.teleporting(passenger)
        or rider.carry
        or rider.escape_cast
        or Rescue.dig_busy(passenger, rider)
        or NPC.HasModifier(carrier, "modifier_meepo_fling_held_caster")
    then
        return false
    end
    if NPC.HasModifier(passenger, "modifier_puck_coiled") then return false end
    local ab = NPC.GetAbility(carrier, K.CARRY)
    if
        not castable(carrier, ab)
        or (Ability.GetBehavior(ab) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) == 0
        or distance(pos(carrier), pos(passenger)) > reach(carrier, ab)
    then
        return false
    end
    if not cast(carrier, ab, order.DOTA_UNIT_ORDER_CAST_TARGET, passenger, nil, tag) then return false end
    local claim =
        { id = index(carrier), carrier = carrier, passenger = passenger, mode = mode, target = target, at = S.now }
    S.carries[claim.id] = claim
    driver.carry, rider.carry = claim, claim
    return true
end
local function release_claim(id, claim)
    if claim.confirmed and alive(claim.passenger) then
        local r = record(claim.passenger)
        local hp, threshold = Unit.hp_pct(claim.passenger), ui.save_shard_hp:Get()
        if r and (claim.mode == "save" or hp <= threshold) and hp < math.max(60, threshold + 12) then
            hold_for_recovery(claim.passenger, threshold)
            r.save_landing = true
        end
    end
    for _, u in ipairs({ claim.carrier, claim.passenger }) do
        if u and Entity.IsEntity(u) then
            local r = record(u)
            if r and r.carry == claim then r.carry = nil end
        end
    end
    if claim.confirmed and claim.safe_release and ui.save_shard:Get()
        and ui.smart:Get() and alive(claim.carrier) then
        local driver = record(claim.carrier)
        if driver and not manually_controlled(driver) then driver.post_shard, driver.post_move = S.now + 1.5, nil end
    end
    S.carries[id] = nil
end
local function fling_range(carrier, release, carry)
    if release and Ability.GetLevel(release) > 0 then
        local native = Ability.GetCastRange(release) or 0
        if native > 0 then return native + (NPC.GetCastRangeBonus(carrier) or 0) end
        local range = special(release, "range")
        if range > 0 then return range + (NPC.GetCastRangeBonus(carrier) or 0) end
    end
    local rank = carry and math.max(1, math.min(4, Ability.GetLevel(carry))) or 1
    return 600 + (rank - 1) * 100 + (NPC.GetCastRangeBonus(carrier) or 0)
end
function Rescue.release_lane(carrier, passenger, fling, point, range)
    local here = pos(carrier)
    local lead = fling_lead(carrier, fling, nil, point)
    if not Rescue.safe_arrival(passenger, point, lead, true) then return end
    local home_gain = distance(here, S.fountain) - distance(point, S.fountain)
    if #S.dodge_zones == 0 then return home_gain end
    local penalty = 0
    for i = 1, 2 do
        local part = i / 3
        local p = Vector(here.x + (point.x - here.x) * part, here.y + (point.y - here.y) * part, here.z)
        if not Rescue.safe_arrival(passenger, p, lead * part, true) then penalty = penalty + range end
    end
    return home_gain - penalty
end
local function escape_landing(carrier, passenger, fling, range)
    local origin, best, score = pos(carrier), nil, -math.huge
    if not S.fountain then return nil end
    local base_angle = math.atan(S.fountain.y - origin.y, S.fountain.x - origin.x)
    for i = 0, 15 do
        local angle = base_angle + i * math.pi / 8
        local point = Vector(origin.x + range * math.cos(angle), origin.y + range * math.sin(angle), origin.z)
        if
            safe(point, 540)
            and not Rescue.ward_danger(point)
            and GridNav.IsTraversable(point)
            and #(Trees.InRadius(point, 60, true) or {}) == 0
            and #(TempTrees.InRadius(point, 60) or {}) == 0
        then
            local nearest_enemy = 1800
            for _, e in pairs(S.memory) do
                nearest_enemy = math.min(nearest_enemy, distance(point, e.pos))
            end
            local lane = Rescue.release_lane(carrier, passenger, fling, point, range)
            local value = lane and (nearest_enemy + lane * 0.85) or -math.huge
            for _, tower in ipairs(S.own_towers) do
                if distance(tower, point) < 750 then
                    value = value + 180
                    break
                end
            end
            if value > score then
                best, score = point, value
            end
        end
    end
    return best, score
end
function Combat.fling_aim(carrier, passenger, fling, target)
    local here = pos(target)
    if Combat.exposed(here) then return end
    local lead = fling_lead(carrier, fling, target)
    local aim = projected_position(target, here, lead, control(target))
    if Combat.exposed(aim) then return end
    if ui.safe_combo:Get() and not Rescue.safe_arrival(passenger, aim, lead, true) then return end
    return aim, lead
end
function Rescue.pending_dig(claim)
    local u = claim.passenger
    if claim.mode ~= "save" or NPC.HasModifier(u, "modifier_meepo_fling_held") or not free(u, claim, true) or state(u, M.MODIFIER_STATE_ROOTED) then return false end
    local driver = record(claim.carrier)
    if driver and driver.until_at > S.now then return false end
    local shard = NPC.GetAbility(claim.carrier, K.CARRY)
    if shard and Ability.IsInAbilityPhase(shard) then return false end
    local dig = Rescue.emergency_dig(u, Unit.hp_pct(u))
    return dig and castable(u, dig)
end
local function handle_carries(combo_held)
    for id, claim in pairs(S.carries) do
        local u, v = claim.carrier, claim.passenger
        if not alive(u) or not alive(v) or not record(u) or not record(v) or S.now > claim.at + 6 then
            release_claim(id, claim)
        else
            local mod = NPC.GetModifier(v, "modifier_meepo_fling_held")
            local source = mod and Modifier.GetCaster(mod)
            local held = mod and (not source or source == u) and NPC.HasModifier(u, "modifier_meepo_fling_held_caster")
            if not held then
                local expired = claim.confirmed and S.now > (claim.last_held or claim.at) + 0.12
                    or not claim.confirmed and S.now > claim.at + 1.05
                if expired or Rescue.pending_dig(claim) or (source and source ~= u) then release_claim(id, claim) end
            else
                claim.held_since = claim.held_since or S.now
                claim.confirmed, claim.last_held = true, S.now
                if claim.mode == "combo" and combo_held then
                    if targetable(S.target) then
                        claim.target = S.target
                    elseif claim.paused then
                        claim.target = Combat.under_cursor() or claim.target
                    end
                end
                claim.paused = not combo_held
                local fling = NPC.GetAbility(u, K.FLING)
                if not NPC.HasModifier(v, "modifier_puck_coiled") and S.now >= (claim.manual_until or 0) and castable(u, fling) and S.now >= (claim.retry or -math.huge) then
                    local range = fling_range(u, fling, NPC.GetAbility(u, K.CARRY))
                    local save = claim.mode == "save" or (S.shard_danger and ui.save_tools:Get("fling")) or not combo_held or not ui.combo_fling:Get()
                        or not targetable(claim.target)
                        or not combo_scope(u, pos(claim.target))
                        or immune(claim.target)
                        or (ui.combo_bm:Get() and NPC.HasModifier(claim.target, K.MOD_BM) and math.min(
                            Unit.hp_pct(u),
                            Unit.hp_pct(v)
                        ) <= math.max(ui.save_poof_hp:Get(), 35))
                        or Unit.hp_pct(v) <= ui.save_shard_hp:Get()
                        or Unit.hp_pct(u) <= ui.save_shard_hp:Get()
                    local aim, lead
                    if not save and distance(pos(u), pos(claim.target)) > range then
                        claim.out_since = claim.out_since or S.now
                        save = S.now - claim.out_since >= 0.65
                    else
                        claim.out_since = nil
                        if not save then
                            aim, lead = Combat.fling_aim(u, v, fling, claim.target)
                            save = not aim
                        end
                    end
                    local sent = false
                    if save then
                        if range > 40 and ((claim.mode == "combo" and ui.combo_fling:Get()) or (ui.save_tools:Get("fling"))) then
                            local point, score = escape_landing(u, v, fling, range - 24)
                            local alt, score2 = escape_landing(u, v, fling, range * 0.65)
                            if alt and (not point or score2 > score) then point, score = alt, score2 end
                            if point and claim.mode == "save" and score < 500 and S.now - claim.held_since < 0.15
                                and Unit.hp_pct(u) > ui.save_shard_hp:Get()
                                and Rescue.safe_arrival(u, pos(u), 0.15, true) then
                                point = nil
                            end
                            if point then
                                sent = cast(
                                    u,
                                    fling,
                                    order.DOTA_UNIT_ORDER_CAST_POSITION,
                                    nil,
                                    point,
                                    "mcl_release_safe",
                                    false,
                                    claim
                                )
                            elseif free(u, claim) then
                                report_block(u, "mc_reason_fling")
                            end
                            claim.retry = S.now + (point and 0.2 or 0.06)
                        end
                    elseif aim and (remaining(claim.target, K.MOD_FLING_SLOW) <= lead + 0.08 or S.now - claim.at >= 1.5) then
                        if
                            NPC.IsLinkensProtected(claim.target)
                            or NPC.HasModifier(claim.target, "modifier_item_lotus_orb_active")
                        then
                            if distance(pos(u), aim) <= range then
                                sent = cast(
                                    u,
                                    fling,
                                    order.DOTA_UNIT_ORDER_CAST_POSITION,
                                    nil,
                                    aim,
                                    "mcl_release_combo",
                                    false,
                                    claim
                                )
                            end
                        else
                            sent = cast(
                                u,
                                fling,
                                order.DOTA_UNIT_ORDER_CAST_TARGET,
                                claim.target,
                                nil,
                                "mcl_release_combo",
                                false,
                                claim
                            )
                        end
                        if sent then S.fling_flight = { target = claim.target, arrival = S.now + lead + 0.12 } end
                    end
                    if sent then
                        claim.retry = S.now + 0.4
                        claim.safe_release = save and claim.mode == "save"
                    end
                end
            end
        end
    end
end
local function ready_item(u, name, target, point, from_menu, tag, is_save)
    local wait_until = is_save and S.save_item_until or S.item_until
    if S.now < wait_until or not free(u, nil, Orders.emergency_orders[tag]) then return false end
    if name == "item_disperser" and (record(u).dispel_sent or -math.huge) > S.now then return false end
    if tag == "mcl_save_ethereal" then
        local patient = record(target)
        if not patient or S.now < (patient.ethereal_until or -math.huge)
            or S.now < (record(u).ethereal_sent or -math.huge)
            or NPC.HasModifier(target, "modifier_item_ethereal_blade_ethereal") then return false end
    end
    local a = enabled_item(u, name, from_menu)
    if not a then return false end
    local target_pos = target and pos(target) or point
    if target_pos and target ~= u and distance(pos(u), target_pos) > reach(u, a) then return false end
    return a
end
local function send_item(u, a, target, point, tag, is_save)
    local kind = target and order.DOTA_UNIT_ORDER_CAST_TARGET
        or (point and order.DOTA_UNIT_ORDER_CAST_POSITION or order.DOTA_UNIT_ORDER_CAST_NO_TARGET)
    if not cast(u, a, kind, target, point, tag, true) then return false end
    if tag == "mcl_save_ethereal" then
        local until_at = S.now + 0.40 + math.min(0.20, NetChannel.GetAvgLatency() or 0)
        record(target).ethereal_until, record(u).ethereal_sent = until_at, until_at
    end
    if is_save then
        S.save_item_until = S.now + 0.08
    else
        S.item_until = S.now + 0.18
    end
    return true
end

local function use_item(u, name, target, point, from_menu, tag, is_save)
    local a = ready_item(u, name, target, point, from_menu, tag, is_save)
    return a and send_item(u, a, target, point, tag, is_save) or false
end

Rescue.bkb_projectiles = {
    vengefulspirit_magic_missile = "Magic Missile",
    sven_storm_bolt = "Storm Hammer",
    skeleton_king_hellfire_blast = "Wraithfire Blast",
    chaos_knight_chaos_bolt = "Chaos Bolt",
    alchemist_unstable_concoction_throw = "Unstable Concoction",
}
Dodge.tracking = {
    queenofpain_scream_of_pain = { label = "Scream of Pain", damage = "damage" },
    queenofpain_shadow_strike = { label = "Shadow Strike", damage = "strike_damage" },
}
Dodge.tracking_effects = {
    queen_scream_of_pain = "queenofpain_scream_of_pain",
    queen_shadow_strike = "queenofpain_shadow_strike",
}
function Dodge.next_shot(u, r, hard_only)
    local best
    for _, shot in pairs(r.projectiles or EMPTY) do
        if
            shot.label
            and shot.impact_at >= S.now
            and (not best or shot.impact_at < best.impact_at)
            and (
                (hard_only and shot.disable and not shot.piercing)
                or (not hard_only and DodgeStats.allowed(shot.name) and Dodge.risk(u, shot))
            )
        then
            best = shot
        end
    end
    return best
end
Rescue.bkb_casts = {
    npc_dota_hero_earthshaker = { { name = "earthshaker_fissure", width = "fissure_radius" } },
    npc_dota_hero_lina = {
        { name = "lina_light_strike_array", width = "light_strike_array_aoe", ground = true },
        { name = "lina_laguna_blade", burst = true },
    },
    npc_dota_hero_dark_willow = { { name = "dark_willow_terrorize", width = "destination_radius", ground = true } },
    npc_dota_hero_bex = { { name = "bex_cosmic_horrors", width = "impact_radius", ground = true } },
}

do
    local function save_action(prepare, perform)
        return {
            check = function(u, arg) return not not (record(u) and not absent(u) and prepare(u, arg, false)) end,
            use = function(u, arg)
                if not record(u) or absent(u) then return false end
                local ability, extra = prepare(u, arg, true)
                if not ability then return false end
                return perform(u, arg, ability, extra)
            end,
        }
    end

    Rescue.save_actions = {
        dig = save_action(
            function(u)
                if not ui.save_dig:Get() or state(u, M.MODIFIER_STATE_ROOTED) or not free(u, nil, true) then return end
                local a = NPC.GetAbility(u, K.DIG)
                if a and Ability.GetLevel(a) > 0 and castable(u, a) then return a end
            end,
            function(u, dodge, a)
                return cast(
                    u,
                    a,
                    order.DOTA_UNIT_ORDER_CAST_NO_TARGET,
                    nil,
                    nil,
                    dodge and "mcl_dodge_dig" or "mcl_dig"
                )
            end
        ),
        poof = save_action(function(u, dest, notify)
            if not dest or dest == u or not record(dest) or not Rescue.can_save_poof(u) then return end
            local a, landing = prepare_poof(u, dest, "mcl_escape", notify)
            if not a or not free(u, nil, true) then return end
            if Ability.GetLevel(a) > 0 and castable(u, a) then return a, landing end
            if notify then report_poof_block(u, a) end
        end, function(u, dest, a, landing) return send_poof(u, dest, "mcl_escape", a, landing) end),
        blink = save_action(
            function(u, point)
                if not point or Rescue.ward_danger(point) or record(u).dodge_blink_check or not free(u, nil, true) then return end
                local a = Dodge.blink(u)
                if a and distance(pos(u), point) <= special(a, "blink_range") and safe(point, 330) then return a end
            end,
            function(u, point, a)
                return cast(u, a, order.DOTA_UNIT_ORDER_CAST_POSITION, nil, point, "mcl_dodge_blink", true)
            end
        ),
        bkb = save_action(function(u)
            if not ui.save_bkb:Get() or immune(u) then return end
            return ready_item(u, "item_black_king_bar", nil, nil, false, "mcl_save_bkb", true)
        end, function(u, reason, a)
            if not send_item(u, a, nil, nil, "mcl_save_bkb", true) then return false end
            trace_combo_spell("BKB", reason or "save", string.format(" meepo=%d hp=%.0f%%", index(u), Unit.hp_pct(u)))
            return true
        end),
        disperser = save_action(
            function(u)
                if
                    not ui.save_tools:Get("disperser") or NPC.HasModifier(u, "modifier_item_disperser_movespeed_buff")
                then
                    return
                end
                if (record(u).dispel_until or -math.huge) > S.now or Unit.teleporting(u)
                    or state(u, M.MODIFIER_STATE_HEXED) then return end
                local a = ready_item(u, "item_disperser", u, nil, false, "mcl_dispel_self", true)
                if a then return a, u end
                for _, other in ipairs(S.units) do
                    if other ~= u then
                        a = ready_item(other, "item_disperser", u, nil, false, "mcl_dispel", true)
                        if a then return a, other end
                    end
                end
            end,
            function(u, _, a, caster)
                if not send_item(caster, a, u, nil, caster == u and "mcl_dispel_self" or "mcl_dispel", true) then
                    return false
                end
                local until_at = S.now + 0.35 + math.min(0.20, NetChannel.GetAvgLatency() or 0)
                record(u).dispel_until, record(caster).dispel_sent = until_at, until_at
                return true
            end
        ),
    }
end

function Rescue.bkb_cast_threat(u, enemy, rule, dx, dy, dist)
    local a = NPC.GetAbility(enemy, rule.name)
    if not a or not Ability.IsInAbilityPhase(a) then return false end
    local range = reach(enemy, a)
    local forward = Entity.GetRotation(enemy):GetForward()
    local ahead = dx * forward.x + dy * forward.y
    if rule.burst then
        local damage = special(a, "damage") * NPC.GetMagicalArmorDamageMultiplier(u)
        return dist <= range
            and ahead >= dist * 0.92
            and special(a, "pierce_immunity") == 0
            and Entity.GetHealth(u) <= damage * 1.15
    end
    local width = special(a, rule.width)
    if width <= 0 then return false end
    local edge = width + NPC.GetHullRadius(u)
    if rule.ground then range = range + edge end
    return dist <= range and ahead >= -NPC.GetHullRadius(u) and math.abs(dx * forward.y - dy * forward.x) <= edge
end

function Rescue.bkb_threat(u, r)
    local shot = Dodge.next_shot(u, r, true)
    if shot and S.now >= shot.impact_at - 0.32 then return shot.name, 3 end

    local here = pos(u)
    for _, ally in ipairs(S.units) do
        local crown = not absent(ally) and NPC.GetModifier(ally, "modifier_dark_willow_cursed_crown")
        local expiry = crown and Modifier.GetDieTime(crown)
        if expiry and expiry > S.now and expiry <= S.now + 0.32 then
            local radius = special(Modifier.GetAbility(crown), "stun_radius")
            if u == ally or (radius > 0 and distance(here, pos(ally)) <= radius) then
                return "dark_willow_cursed_crown", 3
            end
        end
    end

    for _, entry in ipairs(S.enemies) do
        local enemy = entry.u
        if targetable(enemy) and distance2(entry.pos, here) <= 5522500 then
            local rules = Rescue.bkb_casts[NPC.GetUnitName(enemy)]
            if rules then
                local origin = pos(enemy)
                local dx, dy, dist = here.x - origin.x, here.y - origin.y, distance(here, origin)
                for _, rule in ipairs(rules) do
                    if Rescue.bkb_cast_threat(u, enemy, rule, dx, dy, dist) then return rule.name, 2 end
                end
            end
        end
    end
end

local needs_dispel

function Rescue.guard_with_bkb()
    if S.now < S.save_item_until then return end
    for _, u in ipairs(S.units) do
        if free(u, nil, true) and needs_dispel(u, Unit.hp_pct(u), ui.save_poof_hp:Get()) then
            if Rescue.save_actions.disperser.use(u) then return end
        end
    end
    for _, u in ipairs(S.units) do
        if
            ui.save_bkb:Get()
            and free(u, nil, true)
            and NPC.IsSilenced(u)
            and (record(u).dispel_until or -math.huge) <= S.now
            and state(u, M.MODIFIER_STATE_ROOTED)
            and Unit.hp_pct(u) <= math.max(ui.save_poof_hp:Get(), 40)
        then
            if Rescue.save_actions.bkb.use(u, "silence+root") then return end
        end
    end
    if ui.dodger:Get() or not ui.save_bkb:Get() then return end
    local chosen, reason, priority, hp
    for _, u in ipairs(S.units) do
        if Rescue.save_actions.bkb.check(u) then
            local spell, rank = Rescue.bkb_threat(u, record(u))
            local health = Unit.hp_pct(u)
            if spell and (not chosen or rank > priority or (rank == priority and health < hp)) then
                chosen, reason, priority, hp = u, spell, rank, health
            end
        end
    end
    if chosen then Rescue.save_actions.bkb.use(chosen, reason) end
end

local function has_regen(u)
    return NPC.HasItem(u, "item_tango", true)
        or NPC.HasItem(u, "item_tango_single", true)
        or NPC.HasModifier(u, "modifier_tango_heal")
        or NPC.HasModifier(u, "modifier_flask_healing")
end
local function real_kill_threat(u)
    local here = pos(u)
    local hp = Unit.hp_pct(u)
    local r = record(u)
    local f = r and r.forecast
    if f and (f.loss >= hp or f.soon >= hp * 0.6) then return true end
    for _, e in ipairs(S.enemies) do
        if e.real and targetable(e.u) then
            local d = distance(here, e.pos)
            if d < 900 then
                if d < 500 and hp < 35 then return true end
            end
        end
    end
    return false
end
local function tp_home(u, requested)
    if not requested and not ui.save_tp:Get() then return false end
    if requested and record(u) then Farm.release_guard(record(u)) end
    if not S.fountain or distance(pos(u), S.fountain) < 1400 or state(u, M.MODIFIER_STATE_ROOTED) then return false end
    local hp = Unit.hp_pct(u)
    if not requested and has_regen(u) and hp > 25 and not real_kill_threat(u) then return false end
    if not requested and enemy_at(pos(u), 700) then return false end
    local tp = NPC.GetItemByIndex(u, 15)
    if not tp or Ability.GetName(tp) ~= K.TP then return false end
    local r = record(u)
    local forecast = r and r.forecast
    if not requested and ui.smart:Get() then
        if not Rescue.tp_survives(u, r, tp, hp) then return false end
    elseif forecast and (forecast.control < math.huge or forecast.loss >= hp) then return false end
    if
        (Item.GetCurrentCharges(tp) or 0) <= 0
        and not NPC.HasItem(u, "item_travel_boots", true)
        and not NPC.HasItem(u, "item_travel_boots_2", true)
    then
        return false
    end
    return cast(u, tp, order.DOTA_UNIT_ORDER_CAST_POSITION, nil, S.fountain, "mcl_tp_home", true)
end
local function hard_control(u)
    for _, name in ipairs(K.MOD_HARD_CC) do
        if NPC.HasModifier(u, name) then return true end
    end
    if state(u, M.MODIFIER_STATE_ROOTED) and control(u) >= 1.1 then return true end
    local stunned = NPC.IsStunned(u)
    local hexed = state(u, M.MODIFIER_STATE_HEXED)
    if not stunned and not hexed then return false end
    local mask = (1 << M.MODIFIER_STATE_STUNNED) | (1 << M.MODIFIER_STATE_HEXED)
    local left = 0
    for _, mod in ipairs(NPC.GetModifiers(u) or EMPTY) do
        local enabled = Modifier.GetState(mod)
        if enabled and (enabled & mask) ~= 0 then
            local die = Modifier.GetDieTime(mod) or 0
            left = math.max(left, die <= 0 and 2.0 or (die - S.now))
        end
    end
    if hexed and left == 0 then left = 1.5 end
    return left >= 1.1
end
needs_dispel = function(u, hp, escape_thr)
    if not ui.save_tools:Get("disperser") or NPC.HasModifier(u, "modifier_item_disperser_movespeed_buff") then
        return false
    end
    local high_thr = math.max(escape_thr, ui.save_dig_hp:Get())
    local r = record(u)
    if r and r.hex_recovery and S.now <= r.hex_recovery and not NPC.IsSilenced(u)
        and not state(u, M.MODIFIER_STATE_ROOTED) and Rescue.can_save_poof(u) and Rescue.escape_anchor(u)
        and Unit.can_cast(u, NPC.GetAbility(u, K.POOF)) then return false end
    if r and (r.silence_retry or -math.huge) > S.now and NPC.IsSilenced(u) and enemy_at(pos(u), 1200, true) then return true end
    if hp <= high_thr and (NPC.IsSilenced(u) or state(u, M.MODIFIER_STATE_ROOTED)) then return true end
    if hp <= math.max(high_thr + 18, 55) then
        for _, mod in ipairs(K.MOD_DISPEL_DANGER) do
            if NPC.HasModifier(u, mod) then return true end
        end
    end
    return false
end
local function threatened(u)
    if Rescue.ice_floor(u) > 0 then return true end
    local r = record(u)
    local cosmic_near = false
    for _, z in ipairs(S.dodge_zones) do
        if z.circle and (z.name == "bex_cosmic_horrors" or z.name == "bex_howling_mass") and not immune(u) then
            local gap, hit, _, _, ends = Dodge.clearance(z, pos(u), NPC.GetHullRadius(u))
            if gap < 0 and ends >= S.now and (hit > S.now or z.name == "bex_howling_mass") then
                cosmic_near = true
                break
            end
        end
    end
    if
        Windguild.urgent(r)
        or cosmic_near
        or (r.forecast and r.forecast.soon > 0)
        or enemy_at(pos(u), 1100, true)
        or NPC.HasModifier(u, K.MOD_DUEL)
    then
        return true
    end
    if distance(pos(u), S.fountain) <= 750 then return r.hurt_at_home and r.hurt and S.now - r.hurt < 0.35 end
    return Unit.hp_pct(u) <= 18 or (r.hurt and S.now - r.hurt < 1)
end
local function combat_source(src)
    return src
        and Entity.IsEntity(src)
        and not NPC.IsNeutral(src)
        and (NPC.IsHero(src) or NPC.IsTower(src) or NPC.IsBoss(src))
end
local function dig_threat(u)
    if Rescue.ice_floor(u) > 0 then return true end
    if enemy_at(pos(u), 1250, true) or NPC.HasModifier(u, K.MOD_DUEL) then return true end
    local r = record(u)
    if Windguild.early_dig(r) then return true end
    if r then
        if ((r.hurt and S.now - r.hurt < 1) or (r.forecast and (r.forecast.soon or 0) > 0))
            and enemy_at(pos(u), 1250) then return true end
        for _, shot in pairs(r.projectiles or EMPTY) do
            if combat_source(shot.source) and (shot.impact_at or 0) >= S.now then return true end
        end
    end
    for _, z in ipairs(S.dodge_zones) do
        if combat_source(z.source) and not z.warning then
            local gap, _, _, _, ends = Dodge.clearance(z, pos(u), NPC.GetHullRadius(u))
            if gap < 0 and ends >= S.now then return true end
        end
        if z.circle and (z.name == "bex_cosmic_horrors" or z.name == "bex_howling_mass") and not immune(u) then
            local gap, hit, _, _, ends = Dodge.clearance(z, pos(u), NPC.GetHullRadius(u))
            if gap < 0 and ends >= S.now and (hit > S.now or z.name == "bex_howling_mass") then return true end
        end
    end
    return false
end

function Rescue.can_save_poof(u)
    if not ui.save_poof:Get() then return false end
    if Unit.is_anchor(u) and (not S.fountain or distance2(pos(u), S.fountain) <= 168100) then return false end
    local who = ui.save_who:Get()
    return who == 0 or (who == 1 and u ~= S.main) or (who == 2 and u == S.main)
end

local function recent_health_loss(u, hp)
    local r = record(u)
    if not r or not r.hurt or not r.hp_sample_at or S.now - r.hurt > 0.55 then return 0 end
    local elapsed = math.max(0.20, S.now - r.hp_sample_at)
    return math.max(r.hp_loss_rate or 0, (r.hp_sample - hp) / elapsed)
end

function Rescue.shard_risk(u, hp, margin)
    local threshold = ui.save_shard_hp:Get()
    if hp <= threshold + margin then return true end
    if not ui.smart:Get() then return false end
    local r = record(u)
    local incoming = r and r.forecast and (r.forecast.soon + (r.forecast.mirror_arrival or 0)) or 0
    local rate = recent_health_loss(u, hp)
    return hp - incoming - math.min(40, rate * 0.45) <= threshold + margin
        or Windguild.lethal_before(r, 0.55)
end
function Rescue.defer_pickup(u, hp)
    local r = record(u)
    if not r then return false end
    if not S.combo_held or not ui.smart:Get() or not ui.safe_combo:Get() or not targetable(S.target)
        or hp <= ui.save_shard_hp:Get() or not commandable(u) or hard_control(u)
        or distance(pos(u), pos(S.target)) > 850 or r.escape_cast
        or (r.burst_eta and r.burst_eta <= 0.85) or Windguild.lethal_before(r, 0.85) then
        r.shard_pressure = nil
        return false
    end
    local rate = recent_health_loss(u, hp)
    local incoming = r.forecast and (r.forecast.soon + (r.forecast.mirror_arrival or 0)) or 0
    if hp - incoming - rate * 0.65 <= 18 then
        r.shard_pressure = nil
        return false
    end
    if not Rescue.shard_risk(u, hp, 0) then
        r.shard_pressure = nil
        return true
    end
    r.shard_pressure = r.shard_pressure or S.now
    return S.now - r.shard_pressure < 0.14
end
function Rescue.locked_patient(u, r, hp)
    if not r or r.escape_cast or not ui.smart:Get() or hp > math.min(82, ui.save_shard_hp:Get() + 30) then return false end
    if not NPC.IsSilenced(u) or not state(u, M.MODIFIER_STATE_MUTED) then return false end
    return recent_health_loss(u, hp) >= 8 or (r.forecast and r.forecast.soon >= 10) or NPC.IsStunned(u)
end
local function cc_rescue(u)
    if not ui.save_shard:Get() then return false end
    local hp = Unit.hp_pct(u)
    local r = record(u)
    if r and r.burst_eta and r.burst_eta <= 0.65 and not r.escape_cast then r.shard_pressure = nil return true end
    if not enemy_at(pos(u), 1250) then return false end
    if Rescue.locked_patient(u, r, hp) then return true end
    if Rescue.defer_pickup(u, hp) then return false end
    if Rescue.shard_risk(u, hp, 0) then return true end
    if r and r.hex_recovery and S.now <= r.hex_recovery and not commandable(u)
        and hp <= ui.save_shard_hp:Get() + 24 and Rescue.shard_risk(u, hp, 12) then return true end
    return hp <= ui.save_shard_hp:Get() + 12 and hard_control(u)
end

function Rescue.dig_rate(r, hp)
    if not r or not r.dig_chain or S.now - r.dig_chain > 0.25 then return 0 end
    return recent_health_loss(r.unit, hp)
end

function Rescue.safe_arrival(u, point, duration, check_combo)
    if not point then return false end
    if (not check_combo and not ui.smart:Get()) or #S.dodge_zones == 0 then return true end
    local arrival, hull = S.now + duration, NPC.GetHullRadius(u) + 32
    for _, z in ipairs(S.dodge_zones) do
        if not z.targeted and not z.warning then
            local gap, hit, _, _, ends = Dodge.clearance(z, point, hull)
            if gap < 0 and ends >= arrival - 0.12 and hit <= arrival + 0.55 then return false end
        end
    end
    return true
end

function Forecast.prune_projectiles(r, now)
    local shots = r.projectiles
    if not shots then return end
    local dodge
    for key, shot in pairs(shots) do
        if shot.impact_at < now then
            if r.dodge and r.dodge.threat == shot then r.dodge = nil end
            if shot.impact_at + 0.5 < now then shots[key] = nil end
        elseif shot.label then
            dodge = true
        end
    end
    r.has_dodge_shot = dodge
    if not next(shots) then r.projectiles = nil end
end

function Forecast.track_projectile(d, r)
    local source, target = d.source, d.target
    if
        not r
        or not ui.enable:Get()
        or not alive(source)
        or not Entity.IsNPC(source)
        or Entity.GetTeamNum(source) == Entity.GetTeamNum(target)
        or absent(target)
    then
        return
    end
    if NPC.IsNeutral(source) and not NPC.IsBoss(source) then return end
    if not NPC.IsHero(source) and not NPC.IsTower(source) and not NPC.IsBoss(source) then return end
    local smart = ui.smart:Get()
    local ability, name, label, stun, damage, physical, pure
    if d.isAttack then
        if not smart or NPC.IsIllusion(source) then return end
        damage = (NPC.GetTrueDamage(source) + NPC.GetTrueMaximumDamage(source)) * 0.5
        if not (damage > 0) then return end
        physical = true
    else
        if not smart and not ui.save_bkb:Get() and not ui.dodger:Get() then return end
        ability = d.ability and Entity.IsEntity(d.ability) and Entity.IsAbility(d.ability) and d.ability
        name = ability and Ability.GetName(ability) or Dodge.tracking_effects[Dodge.effect_name(d)]
        if not name or (ui.dodger:Get() and Dodge.zoned_spells[name]) then return end
        if not ability then ability = NPC.GetAbility(source, name) end
        stun = Rescue.bkb_projectiles[name]
        local tracking = Dodge.tracking[name]
        label = stun or (tracking and tracking.label)
        if not label and not smart then return end
        damage = tracking and special(ability, tracking.damage) or 0
        if ability then
            if damage <= 0 then damage = Ability.GetDamage(ability) or 0 end
            if damage <= 0 and stun then damage = special(ability, "damage") end
            local kind = Ability.GetDamageType(ability)
            physical = kind == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL
            pure = kind == Enum.DamageTypes.DAMAGE_TYPE_PURE
        end
        if not (damage > 0) then
            if not label then return end
            damage = 0
        end
    end
    local speed = d.moveSpeed or 0
    if speed <= 0 then speed = d.original_move_speed or 0 end
    if speed <= 0 and ability then speed = Windguild.number("GetTrackingProjectileSpeed", ability, 6000) end
    if not (speed > 0) then return end
    local travel = distance(pos(source), pos(target)) / speed
    if not (travel >= 0 and travel < math.huge) then return end
    local now = GameRules.GetGameTime()
    local handle = d.handle and d.handle ~= 0 and d.handle
    local tick = d.launch_tick and d.launch_tick > 0 and d.launch_tick
    local key = handle or (tick and (index(source) .. ":" .. (name or "attack") .. ":" .. tick)) or d
    local shots = r.projectiles or {}
    local old = shots[key]
    if old then
        if old.impact_at >= now then return end
        Forecast.prune_projectiles(r, now)
        if shots[key] and tick and old.launch_tick == tick and old.source == source then return end
    end
    r.projectiles = shots
    shots[key] = {
        source = source,
        damage = damage,
        impact_at = now + travel,
        handle = handle,
        launch_tick = tick,
        name = name,
        label = label,
        attack = d.isAttack,
        physical = physical,
        pure = pure,
        disable = stun ~= nil,
        disjoint = d.dodgeable == true,
        targeted = true,
    }
    if label then r.has_dodge_shot = true end
end


function Forecast.mirror_casts()
    local casts, previous, active = {}, S.enemy_poofs or {}, {}
    local receivers = {}
    if ui.smart:Get() then
        for _, e in ipairs(S.enemies) do
            if e.real and alive(e.u) and NPC.GetUnitName(e.u) == "npc_dota_hero_meepo" then
                receivers[#receivers + 1] = e.pos
                local a = NPC.GetAbility(e.u, K.POOF)
                if a and (Ability.IsInAbilityPhase(a) or Ability.IsChannelling(a)) then
                    local cp = Ability.GetCastPoint(a, true) or 0
                    local duration = special(a, "cast_duration")
                    if duration <= 0 then duration = cp end
                    if cp > 0 then duration = math.min(cp, duration) end
                    local due = previous[a] or S.now + math.max(0, duration)
                    active[a] = due
                    casts[#casts + 1] = {point = e.pos, a = a, radius = special(a, "radius"),
                        due = math.max(S.now, due), receivers = receivers}
                end
            end
        end
    end
    S.enemy_poofs = active
    return casts
end

Forecast.context = {}
function Forecast.consider(z, hit)
    local ctx = Forecast.context
    local dt = hit - S.now
    if dt < 0 or dt > ctx.horizon then return end
    if z.disable then
        if dt < ctx.control then ctx.control = dt end
        if not ctx.last_control or dt > ctx.last_control then ctx.last_control = dt end
        if not z.piercing and dt < ctx.blockable_control then ctx.blockable_control = dt end
    end
    local damage = Forecast.estimate_damage(ctx.u, z, ctx.here)
    if damage <= 0 then return end
    if not ctx.poof_deadline then
        ctx.poof_deadline = ctx.poof_a and (poof_time(ctx.poof_a) + 0.12) or 0.5
        ctx.before_poof = 0
    end
    if dt <= ctx.poof_deadline then ctx.before_poof = ctx.before_poof + damage end
    ctx.total = ctx.total + damage
    if dt < ctx.first then ctx.first = dt end
    if dt <= 0.6 then ctx.soon = ctx.soon + damage end
end

function Forecast.for_unit(u, r, horizon, casts)
    Forecast.prune_projectiles(r, S.now)
    local here, hull, protected = pos(u), NPC.GetHullRadius(u), immune(u)
    local poof_a = NPC.GetAbility(u, K.POOF)
    local ctx = Forecast.context
    ctx.u, ctx.here, ctx.horizon, ctx.poof_a = u, here, horizon, poof_a
    ctx.total, ctx.soon, ctx.first, ctx.control, ctx.blockable_control = 0, 0, math.huge, math.huge, math.huge
    ctx.last_control, ctx.poof_deadline, ctx.before_poof = nil, nil, nil
    for _, z in ipairs(S.dodge_zones) do
        if
            not z.warning
            and not z.trap
            and (not z.ground_aim or z.circle)
            and (not z.targeted or z.target == u)
            and (z.piercing or not protected)
        then
            local gap, hit = Dodge.clearance(z, here, hull)
            if gap < 0 then Forecast.consider(z, hit) end
        end
    end
    for _, shot in pairs(r.projectiles or EMPTY) do
        if
            shot.impact_at >= S.now
            and (shot.attack or not protected)
            and (not shot.label or DodgeStats.allowed(shot.name))
        then
            Forecast.consider(shot, shot.impact_at)
        end
    end
    local total, soon, first, control = ctx.total, ctx.soon, ctx.first, ctx.control
    local blockable_control, before_poof = ctx.blockable_control, ctx.before_poof
    local poof_deadline, last_control = ctx.poof_deadline, ctx.last_control
    local burst, arrival = 0, 0
    for _, cast in ipairs(casts or EMPTY) do
        local dt = cast.due - S.now
        if dt <= horizon and cast.radius > 0 and distance(here, cast.point) <= cast.radius then
            local a = cast.a
            local damage = special(a, "poof_damage")
            if damage <= 0 then damage = 50 + 30 * math.max(0, Ability.GetLevel(a) - 1) end
            local kind = Ability.GetDamageType(a)
            if kind == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then
                damage = damage * NPC.GetArmorDamageMultiplier(u)
            elseif kind ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then
                damage = damage * NPC.GetMagicalArmorDamageMultiplier(u)
            end
            if damage > 0 then
                total = total + damage
                first = math.min(first, dt)
                if dt <= 0.6 then
                    soon, burst = soon + damage, burst + damage
                    local grouped = #cast.receivers >= 2
                    for _, point in ipairs(cast.receivers) do
                        if distance(here, point) > cast.radius then grouped = false break end
                    end
                    if grouped then arrival = arrival + damage end
                end
                if dt <= (poof_deadline or (poof_a and poof_time(poof_a) + 0.12 or 0.5)) then
                    before_poof = (before_poof or 0) + damage
                end
            end
        end
    end
    if total == 0 and control == math.huge then return end
    local maxhp = Entity.GetMaxHealth(u)
    local scale = maxhp > 0 and 100 / maxhp or 0
    local forecast = r.forecast or {}
    forecast.damage, forecast.first, forecast.control = total, first, control
    forecast.mirror_damage, forecast.mirror_arrival = burst, arrival * scale
    forecast.blockable_control = blockable_control
    forecast.chain_control = last_control and last_control - control >= 0.20
    forecast.before_poof = (before_poof or 0) * scale
    forecast.loss, forecast.soon = total * scale, soon * scale
    if
        ui.dx:Get()
        and total > 0
        and (not forecast.logged or S.now - forecast.logged > 1 or total > (forecast.previous or 0) + 50)
    then
        DodgeStats.add(
            r,
            "mc_forecast",
            "HP",
            string.format(
                "hp=%.0f%% incoming=%.0f first=%.2f control=%.2f",
                Unit.hp_pct(u),
                total,
                first,
                control < math.huge and control or -1
            ),
            string.format(" ~%.0f", total)
        )
        forecast.logged = S.now
    end
    forecast.previous = total
    return forecast
end

function Forecast.update()
    local casts = Forecast.mirror_casts()
    local smart, dodge = ui.smart:Get(), ui.dodger:Get()
    local horizon = ui.horizon:Get() * 0.001
    for _, u in ipairs(S.units) do
        local r = record(u)
        if r then
            local forecast
            if #casts > 0 or r.projectiles or (smart and dodge and #S.dodge_zones > 0) then
                if absent(u) or state(u, M.MODIFIER_STATE_INVULNERABLE) then
                    r.projectiles, r.has_dodge_shot = nil, nil
                elseif smart then
                    forecast = Forecast.for_unit(u, r, horizon, casts)
                else
                    Forecast.prune_projectiles(r, S.now)
                end
            end
            r.forecast = forecast
            if (S.wg and ui.wg:Get() and ui.wg_prediction:Get()) or r.wg_lethal then
                Windguild.prediction(u, r, horizon)
            end
        end
    end
end

function Rescue.hex_threat(u, include_silence)
    if not ui.smart:Get() then return end
    local r = record(u)
    if not r then return end
    if r.hex_tick == S.now then return r.hex_source or (include_silence and r.silence_source) end
    r.hex_tick, r.hex_source, r.silence_source = S.now, nil, nil
    if immune(u) or NPC.IsLinkensProtected(u) then return end
    local here = pos(u)
    for _, e in ipairs(S.enemies) do
        local enemy = e.u
        if e.real and targetable(enemy) and commandable(enemy) then
            local d = distance(here, e.pos)
            local item = NPC.GetItem(enemy, "item_sheepstick")
            if item and castable(enemy, item, true) and d <= reach(enemy, item) then
                r.hex_source = enemy
                return enemy
            end
            if not r.silence_source then
                local silence = NPC.GetItem(enemy, "item_bloodthorn")
                if not silence or not castable(enemy, silence, true) then silence = NPC.GetItem(enemy, "item_orchid") end
                if silence and castable(enemy, silence, true) and d <= reach(enemy, silence) then
                    r.silence_source = enemy
                end
            end
            local hero = NPC.GetUnitName(enemy)
            local name = hero == "npc_dota_hero_lion" and "lion_voodoo"
                or hero == "npc_dota_hero_shadow_shaman" and "shadow_shaman_voodoo"
            local spell = name and NPC.GetAbility(enemy, name)
            if spell and Ability.GetLevel(spell) > 0 and castable(enemy, spell) and d <= reach(enemy, spell) then
                r.hex_source = enemy
                return enemy
            end
        end
    end
    if include_silence then return r.silence_source end
end

function Rescue.after_shard(u, r)
    if not r or not r.post_shard then return end
    if S.now >= r.post_shard or not ui.smart:Get() or not ui.save_shard:Get() or manually_controlled(r)
        or r.escape_cast or r.combat_poof or r.precast then
        r.post_shard = nil
        return
    end
    local enemy = Rescue.hex_threat(u) or enemy_at(pos(u), 850, true)
    if not enemy then return end
    return enemy
end

function Rescue.poof_window(u, a, hp, rate, last_chance, dest)
    if not ui.smart:Get() then return true end
    local r = record(u)
    local f = r and r.forecast
    local duration = poof_time(a) + 0.12
    if dest then duration = duration + Rescue.escape_delay(r) + math.min(0.45, NPC.GetTimeToFace(u, dest) or 0) end
    local retry = dest and r and r.escape_interrupted and S.now - r.escape_interrupted < 2
    if f and f.control <= duration + (retry and 0.18 or 0) then return false end
    if retry and last_chance and f and (f.before_poof or 0) >= hp then return false end
    local floor = Rescue.ice_floor(u)
    if last_chance and floor == 0 then return true end
    hp = hp - floor
    if Windguild.lethal_before(r, duration) or (f and f.before_poof >= hp) then return false end
    local pressure = rate or recent_health_loss(u, hp)
    local incoming = f and f.before_poof or 0
    local window = math.min(duration, 0.5)
    if pressure > 0 and (floor > 0 or enemy_at(pos(u), 850, true)) then window = duration end
    return hp > pressure * window + incoming + (f and f.mirror_arrival or 0)
end

function Rescue.emergency_dig(u, hp)
    if not ui.save_dig:Get() or not dig_threat(u) then return end
    local floor = Rescue.ice_floor(u)
    local threshold = math.max(ui.save_dig_hp:Get(), floor > 0 and floor + 10 or 0)
    local r = record(u)
    local f = r and r.forecast
    local pressure = ui.smart:Get() and Rescue.dig_rate(r, hp) or 0
    local cosmic = false
    for _, z in ipairs(S.dodge_zones) do
        if z.circle and (z.name == "bex_cosmic_horrors" or z.name == "bex_howling_mass") and not immune(u) then
            local gap, hit, _, _, ends = Dodge.clearance(z, pos(u), NPC.GetHullRadius(u))
            if gap < 0 and hit <= S.now + 0.48 and ends >= S.now and (hit > S.now or z.name == "bex_howling_mass") then
                cosmic = true
                break
            end
        end
    end
    local projected = f and (f.soon + (f.mirror_arrival or 0)) or 0
    local after = hp - projected
    local damage_worth = projected > 0 and projected >= hp * 0.28
    local echo_cluster = false
    if damage_worth then
        local clustered = 0
        for _, other in ipairs(S.units) do
            if other ~= u and distance(pos(u), pos(other)) < 400 then clustered = clustered + 1 end
        end
        if clustered >= 2 then
            for _, z in ipairs(S.dodge_zones) do
                if z.name == "earthshaker_echo_slam" then
                    echo_cluster = true
                    break
                end
            end
        end
    end
    local imminent = ui.smart:Get() and f and (f.control or math.huge) <= 0.55 and f.control > 0
        and hp <= math.min(75, threshold + 40) and not manually_controlled(r)
        and not r.carry and not r.escape_cast
        and ((f.chain_control and projected > 0 and r.hurt and S.now - r.hurt < 0.65)
            or hp - math.max(projected, f.before_poof or 0) - math.max(pressure, recent_health_loss(u, hp)) * 0.65 <= threshold)
    local control_risk = ui.smart:Get() and hp <= threshold + 25 and hp > threshold
        and not manually_controlled(r) and not r.escape_cast and not r.carry
        and hp - math.max(pressure, recent_health_loss(u, hp)) * 1.15 - projected <= threshold
        and Rescue.hex_threat(u, true)
    local urgent = (floor > 0 and hp - math.max(projected, pressure * 0.65) <= floor + 6)
        or Windguild.early_dig(r)
        or control_risk
        or cosmic
        or (damage_worth and (not echo_cluster or projected >= hp * 0.35))
        or (f and f.soon > 0 and after <= threshold)
        or (pressure >= 20 and hp - pressure * 0.45 <= 0)
    if not urgent and not imminent and hp > threshold + 30 then return end
    local dig = NPC.GetAbility(u, K.DIG)
    if
        not dig
        or Ability.IsHidden(dig)
        or Ability.GetLevel(dig) < 1
        or not Ability.IsReady(dig)
        or NPC.GetMana(u) < (Ability.GetManaCost(dig) or 0)
    then
        return
    end
    if imminent and f.control >= (Ability.GetCastPoint(dig, true) or 0) + 0.04 then return dig end
    local loss = recent_health_loss(u, hp)
    if
        not urgent
        and r
        and S.now < (r.dodge_respite or -math.huge)
        and hp - math.max(loss * 0.30, f and f.soon or 0) > 12
    then
        return
    end
    local cast_time = math.max(0.2, Ability.GetCastPoint(dig, true) or 0)
    local window = cast_time + 0.38
    if pressure >= 20 then window = math.max(window, 0.65) end
    if urgent or hp <= threshold or (loss >= 20 and hp - loss * window <= threshold) then return dig end
end

function Rescue.home_anchor(u)
    local anchor, fountain = S.anchor, S.fountain
    local r = record(anchor)
    if not fountain or not r or absent(anchor) or not Rescue.stable_destination(anchor) then return end
    local destination = Rescue.poof_landing(u, anchor)
    if
        destination and distance(destination, fountain) <= 750
        and (Unit.hp_pct(anchor) >= 38 or Rescue.resting_destination(anchor, destination))
        and distance(pos(u), destination) >= 400
        and safe(destination, 900)
        and not Rescue.ward_danger(destination)
        and not Farm.gank_near(destination)
        and Rescue.safe_arrival(u, destination, poof_time(NPC.GetAbility(u, K.POOF)))
    then
        return anchor
    end
end

function Rescue.field_ready(u, cover)
    if not u or not cover or cover == u or cover == S.main or not ui.anchor:Get() or not ui.save_poof:Get()
        or not ui.safe_combo:Get() or (S.combo_crowd or 0) < 2 or absent(cover) then return false end
    local r = record(cover)
    return r and not manually_controlled(r) and (r.manual or 0) <= S.now and not r.carry and not r.escape_cast
        and not r.combat_poof and not r.precast and not Unit.teleporting(cover)
        and not Rescue.ward_danger(pos(cover)) and Combat.cover_ready(u, cover)
end

function Rescue.escape_anchor(u)
    local home = Rescue.home_anchor(u)
    if home then return home end
    if Rescue.field_ready(u, S.combo_cover) then return S.combo_cover end
end

function Rescue.reserve_escape_poof(u, ability)
    if #S.enemies == 0 then return false, "few_visible_enemies" end
    if not Rescue.can_save_poof(u) then return false, "escape_disabled_for_meepo" end
    if (Ability.GetCooldown(ability) or 0) > 0.05 then return false, "poof_on_cooldown" end
    local point = pos(u)
    local enemies = 0
    for _, enemy in ipairs(S.enemies) do
        if enemy.real and alive(enemy.u) and distance(point, enemy.pos) <= 1050 then
            enemies = enemies + 1
            if enemies >= 3 then break end
        end
    end
    if enemies == 0 then return false, "few_nearby_enemies" end
    local hp = Unit.hp_pct(u)
    if u == S.main and S.combo_held and ui.smart:Get() and ui.safe_combo:Get() and hp <= 75
        and not immune(u) and not manually_controlled(record(u)) then
        local dig = NPC.GetAbility(u, K.DIG)
        local ready = ui.save_dig:Get() and dig and Ability.GetLevel(dig) > 0 and Unit.can_cast(u, dig)
        if not ready and (enemy_at(point, 650, true) or recent_health_loss(u, hp) >= 10)
            and (Rescue.escape_anchor(u) or Combat.cover_ready(u) or retreat_destination(u, true)) then
            return true, "main_escape_only"
        end
    end
    if enemies < 3 then
        local threshold = ui.save_poof_hp:Get()
        local risk = hp <= threshold
        if not risk and ui.smart:Get() then
            local r = record(u)
            local duration = poof_time(ability) + 0.30
            local rate = recent_health_loss(u, hp)
            local incoming = r and r.forecast and r.forecast.loss or 0
            risk = Windguild.lethal_before(r, duration)
                or hp - math.max(incoming, rate >= 15 and rate * duration or 0) <= threshold
        end
        if not risk then return false, "few_nearby_enemies" end
    end
    if not Rescue.escape_anchor(u) and not Combat.cover_ready(u) and not retreat_destination(u, true) then
        return false, "no_safe_anchor"
    end
    if enemies < 3 then return true, "escape_at_risk" end
    if hp <= 80 then return true, "low_hp_near_enemies" end
    for _, other in ipairs(S.units) do
        if other ~= u and alive(other) and Unit.is_saving(other, S.now) and distance(point, pos(other)) <= 850 then
            return true, "nearby_meepo_in_recovery"
        end
    end
    return false, "reserve_not_needed"
end

function Rescue.chain_pressure(u, hp, rate, f, threshold)
    if hp > math.min(86, threshold + 50) or not S.anchor or u == S.anchor then return false end
    local incoming = f and f.soon or 0
    if rate < 12 and incoming < 12 then return false end
    local n, here = 0, pos(u)
    for _, e in ipairs(S.enemies) do
        if e.real and alive(e.u) and distance(here, e.pos) <= 900 then
            n = n + 1
            if n >= 3 then return true end
        end
    end
    return false
end

local function early_escape_destination(u, hp)
    if not Rescue.can_save_poof(u) then return end
    local threshold = ui.save_poof_hp:Get()
    if hp <= threshold then return end
    local r = record(u)
    local f = r.forecast
    local floor = Rescue.ice_floor(u)
    local projected = (floor > 0 and not manually_controlled(r) and hp <= math.min(82, threshold + floor + 8))
        or (f and f.loss > 0 and hp - f.loss <= threshold)
    local rate = recent_health_loss(u, hp)
    local smart = ui.smart:Get() and not manually_controlled(r) and not r.escape_cast
    local follow = smart and ((r.hex_escape and S.now <= r.hex_escape and immune(u))
        or (r.silence_retry and S.now <= r.silence_retry and not NPC.IsSilenced(u)
            and enemy_at(pos(u), 1200, true)))
    local hex = smart and hp <= math.min(80, threshold + 44)
        and (rate >= 8 or (f and f.soon >= 8) or (hp <= threshold + 20 and rate >= 4))
        and Rescue.hex_threat(u, true)
    local chain = smart and Rescue.chain_pressure(u, hp, rate, f, threshold)
    if not chain and not follow and not hex and not projected and (hp > threshold + 40 or rate < 15) then return end
    local a = NPC.GetAbility(u, K.POOF)
    if
        not a
        or Ability.GetLevel(a) <= 0
        or Ability.IsHidden(a)
        or Ability.GetCooldown(a) > 0
        or not Ability.IsActivated(a)
        or Ability.GetAltCastState(a)
        or NPC.GetMana(u) < (Ability.GetManaCost(a) or 0)
    then
        return
    end
    if not Rescue.poof_window(u, a, hp, rate) then return end
    local anchor = Rescue.escape_anchor(u)
    if chain and anchor then return anchor end
    local focused = smart and anchor and rate >= 15 and hp <= 75 and enemy_at(pos(u), 1100, true)
        and hp - rate * (poof_time(a) + 1.5) <= threshold
    if not follow and not hex and not focused and not projected
        and hp - rate * (poof_time(a) + 0.30) > threshold then return end
    local dest = anchor
    if not dest and (follow or hex or projected or enemy_at(pos(u), 1100)) then dest = retreat_destination(u, true) end
    if dest and ui.rescue_trace:Get() and (hex or focused or follow) then
        local why = follow and ((r.silence_retry or -math.huge) > S.now and "after_dispel" or "after_bkb") or hex and "hex" or "focus"
        Trace.rescue_change(u, "early_poof", why .. "/" .. index(dest),
            string.format("reason=%s target=%d hp=%.0f%% loss=%.1f", why, index(dest), hp, rate))
    end
    return dest
end

function Rescue.fountain_note(event, anchor, clone, destination)
    if not ui.rescue_trace:Get() then
        S.fountain_note = nil
        return
    end
    local last = S.fountain_note
    if
        last
        and last.event == event
        and last.anchor == anchor
        and last.clone == clone
        and last.destination == destination
    then
        return
    end
    S.fountain_note = { event = event, anchor = anchor, clone = clone, destination = destination }
    local function describe(u)
        local r = record(u)
        if not r or not alive(u) then return "none" end
        return string.format("#%d/%d hp=%.0f%% mana=%.0f%%", r.slot, index(u), Unit.hp_pct(u), Unit.mp_pct(u))
    end
    Log.Write(
        string.format(
            "[OpenAI Five] Fountain %.2f %s anchor=%s clone=%s destination=%s",
            GameRules.GetDOTATime(false, false),
            event,
            describe(anchor),
            describe(clone),
            describe(destination)
        )
    )
end

function Rescue.continue_fountain_recovery(recovery, anchor, fountain)
    local u = recovery.unit
    if S.now < (recovery.order_until or -math.huge) or not free(u) then return end
    local route
    local target = Rescue.can_save_poof(u) and Rescue.home_anchor(u)
    if target and Rescue.save_actions.poof.use(u, target) then
        recovery.order_until = record(u).until_at + 0.30
        route = "recovery_poof"
    elseif ui.save_tp:Get() and tp_home(u) then
        recovery.order_until = S.now + 0.75
        route = "recovery_tp"
    else
        local here = pos(u)
        if not recovery.waypoint or S.now >= recovery.check_path_at or distance(here, recovery.waypoint) < 140 then
            local point = fountain
            local enemy = enemy_at(here, 850)
            if enemy then
                local threat = pos(enemy)
                if distance(offset(here, fountain, 500), threat) < distance(here, threat) + 100 then
                    point = offset(here, threat, -500)
                end
            end
            recovery.waypoint, recovery.check_path_at = point, S.now + 0.9
        end
        if move(u, recovery.waypoint, "mcl_fountain_walk") then route = "recovery_walk" end
    end
    if route and route ~= recovery.route then
        recovery.route = route
        Rescue.fountain_note(route, anchor, u)
    end
end

function Rescue.finish_fountain_swap(anchor, fountain, home_radius)
    local swap = S.fountain_swap
    if not swap then return false end
    local outgoing = swap.outgoing
    local incoming_record = record(anchor)
    if anchor ~= swap.incoming or not incoming_record or not alive(outgoing) then
        S.fountain_swap = nil
        return false
    end
    local away = distance(pos(outgoing), fountain)
    local r = record(outgoing)
    if away <= home_radius and r and r.manual == swap.manual and S.now < swap.confirm_at
        and S.now >= (swap.stop_retry or -math.huge) and Entity.IsEntity(swap.ability)
        and (Ability.IsInAbilityPhase(swap.ability) or Ability.IsChannelling(swap.ability))
        and alive(swap.destination) and Rescue.ward_danger(Rescue.poof_landing(outgoing, swap.destination, swap.ability))
        and issue(outgoing, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_abort_anchor_swap") then
        swap.stop_retry = S.now + 0.10
        r.until_at = S.now + 0.10
    end
    if away > 750 then
        S.fountain_swap = nil
        incoming_record.fountain_return = nil
        if S.fountain_recovery and S.fountain_recovery.unit == anchor then S.fountain_recovery = nil end
        Rescue.fountain_note("handoff_complete", anchor, outgoing, swap.destination)
    elseif S.now >= math.max(swap.confirm_at, S.anchor_arrival or -math.huge) and not busy(outgoing) then
        S.fountain_swap = nil
        if away <= home_radius and not absent(outgoing) and safe(pos(outgoing), 900) then
            S.anchor, S.anchor_arrival = outgoing, nil
            S.anchor_retry = S.now + 0.65
            Rescue.fountain_note("handoff_cancelled", outgoing, anchor, swap.destination)
        else
            Rescue.fountain_note("departure_unconfirmed", anchor, outgoing, swap.destination)
        end
    end
    return true
end

function Rescue.return_anchor(anchor, fountain)
    local r = record(anchor)
    if not r then return end
    local prev, gap = r.anchor_walk, distance(pos(anchor), fountain)
    if prev and r.last_order == "mcl_anchor" and distance(prev.goal, fountain) < 100 then
        if S.now < prev.check then return end
        if NPC.IsRunning(anchor) and gap < prev.gap - 20 then
            prev.gap, prev.check = gap, S.now + 0.55
            return
        end
    end
    if move(anchor, fountain, "mcl_anchor") then
        r.anchor_walk = { goal = fountain, gap = gap, check = S.now + 0.55 }
    end
end
function Rescue.select_anchor()
    local fountain = S.fountain
    if not fountain or #S.units < 3 or not ui.anchor:Get() or not ui.save_poof:Get() or S.fountain_swap then return end
    local current = S.anchor
    if alive(current) and distance(pos(current), fountain) <= 410 then return end
    local candidate = find_nearest(fountain, S.units, function(u)
        local r = record(u)
        if u == S.main or not r or absent(u) or r.carry or r.precast or r.combat_poof
            or (S.blink and S.blink.caster == u) or manually_controlled(r) or r.manual > S.now then return false end
        local here = pos(u)
        if distance(here, fountain) <= 410 then return Unit.hp_pct(u) >= 38 end
        return not current and (r.incoming_until or -math.huge) <= S.now and not busy(u) and safe(here, 1100)
            and Farm.anchor_route(here, fountain, nil, true)
    end, current and 410 or nil)
    if candidate then
        S.anchor, S.anchor_arrival, S.anchor_retry = candidate, nil, nil
        S.farm_assign[index(candidate)] = nil
        local r = record(candidate)
        local pair = S.fling_pair
        if pair and (candidate == pair.carrier or candidate == pair.ally) then S.fling_pair = nil end
        if distance(pos(candidate), fountain) <= 410 and free(candidate) then Farm.stop_anchor_order(candidate, r) end
        r.stack, r.farm_status, r.anchor_walk = nil, nil, nil
    end
end
function Rescue.maintain_fountain_anchor(zones)
    local anchor, fountain = S.anchor, S.fountain
    if not ui.save_poof:Get() or not anchor or not ui.anchor:Get() or not fountain then
        S.fountain_recovery, S.fountain_swap, S.fountain_note = nil, nil, nil
        return
    end
    local home_radius = 410
    if Rescue.finish_fountain_swap(anchor, fountain, home_radius) then return end
    local recovery = S.fountain_recovery
    if recovery then
        local u = recovery.unit
        local r = record(u)
        if
            u == anchor
            or not r
            or not alive(u)
            or r.manual ~= recovery.manual
            or S.now >= recovery.expires
            or (not Rescue.can_save_poof(u) and not ui.save_tp:Get())
        then
            Rescue.fountain_note("recovery_ended", anchor, u)
            S.fountain_recovery, recovery = nil, nil
        end
    end
    if absent(anchor) then
        local backup = find_nearest(fountain, S.units, function(u)
            local r = record(u)
            return u ~= anchor and u ~= S.main and not absent(u) and not r.carry and Unit.hp_pct(u) >= 38
        end, home_radius)
        if backup then
            S.anchor, S.anchor_arrival = backup, nil
        end
        return
    end
    if distance(pos(anchor), fountain) > home_radius then
        local r = record(anchor)
        if r and not Unit.is_saving(anchor, S.now) and not manually_controlled(r)
            and not r.escape_cast and free(anchor) then
            local here = pos(anchor)
            local target, landing
            if Rescue.can_save_poof(anchor) then target, landing = retreat_destination(anchor, true) end
            if target and landing and distance(landing, fountain) <= 750
                and Rescue.save_actions.poof.use(anchor, target) then return end
            if safe(here, 1100) and Farm.anchor_route(here, fountain, nil, true) then
                Rescue.return_anchor(anchor, fountain)
            elseif r.last_order == "mcl_anchor" and NPC.IsRunning(anchor)
                and issue(anchor, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_stop_anchor") then
                r.last_order, r.anchor_walk = nil, nil
            end
        end
        if recovery and not absent(recovery.unit) and distance(pos(recovery.unit), fountain) > home_radius then
            Rescue.continue_fountain_recovery(recovery, anchor, fountain)
        end
        return
    end

    local home = record(anchor)
    if home then home.anchor_walk = nil end
    local a = NPC.GetAbility(anchor, K.POOF)
    local anchor_block
    if Unit.hp_pct(anchor) < 92 then
        anchor_block = "anchor_healing_hp"
    elseif Unit.mp_pct(anchor) < 65 then
        anchor_block = "anchor_regenerating_mana"
    elseif not safe(pos(anchor), 900) then
        anchor_block = "anchor_unsafe"
    elseif not free(anchor) then
        anchor_block = "anchor_busy"
    elseif not castable(anchor, a) or Ability.GetAltCastState(a) or state(anchor, M.MODIFIER_STATE_ROOTED) then
        anchor_block = "anchor_poof_unavailable"
    end
    local ready = not anchor_block
    local held = S.now < math.max(S.anchor_arrival or -math.huge, S.anchor_retry or -math.huge,
        home and home.incoming_until or -math.huge)
    local delay = ready and poof_time(a) + 0.2 or 0
    local rotation_hp = math.min(75, ui.save_poof_hp:Get() + 20)
    local replacement, destination, candidate
    local lowest, destination_score, return_targets, urgency = math.huge, 0, 0, math.huge
    local incoming = recovery ~= nil
    for _, u in ipairs(S.units) do
        local r = record(u)
        if u ~= anchor and r and not absent(u) and not r.carry then
            local here, hp, mana = pos(u), Unit.hp_pct(u), Unit.mp_pct(u)
            local home = distance(here, fountain) <= home_radius
            local returned = S.now < (r.fountain_return or -math.huge)
            local home_candidate = u ~= S.main
                and home
                and (returned or (recovery and recovery.unit == u) or (r.manual <= S.now and (hp < 85 or mana < 65)))
            if home_candidate then
                incoming = true
                local resources = math.min(hp, mana)
                if hp >= 38 and resources < lowest and not busy(u) and safe(here, 900) then
                    replacement, lowest = u, resources
                end
            elseif not home then
                if u ~= S.main and returned and (busy(u) or r.until_at > S.now) then incoming = true end
                local saving = Unit.is_saving(u, S.now)
                local f = r.forecast
                local forecast_urgent = f and f.soon and f.soon >= 45
                local need = (hp <= rotation_hp and hp) or (mana <= 25 and 100 + mana) or (forecast_urgent and 50)
                if
                    ready
                    and need
                    and u ~= S.main
                    and need < urgency
                    and not saving
                    and not state(u, M.MODIFIER_STATE_ROOTED)
                    and not manually_controlled(r)
                    and (r.manual <= S.now or ui.combo_key:IsDown())
                    and (Rescue.can_save_poof(u) or ui.save_tp:Get())
                    and free(u)
                    and enemy_at(here, 1200)
                then
                    candidate, urgency = u, need
                end
                local projected_hp = hp - recent_health_loss(u, hp) * delay
                if ready and projected_hp >= 65 and not saving and commandable(u) then
                    local landing = Rescue.poof_landing(anchor, u, a)
                    if landing and distance(landing, fountain) >= 1800 then
                        local fighting = enemy_at(landing, 1150)
                        local clearance = fighting and 380 or 900
                        local projected = landing
                        if fighting and not NPC.IsChannellingAbility(u) then
                            projected = projected_position(u, landing, delay, control(u))
                        end
                        local score = projected_hp + (fighting and 100 or 0) + (not need and 40 or 0)
                        if
                            safe(landing, clearance)
                            and not Rescue.ward_danger(landing)
                            and (projected == landing or safe(projected, clearance))
                            and (projected == landing or not Rescue.ward_danger(projected))
                            and (
                                not zones
                                or #zones == 0
                                or Dodge.landing(anchor, projected, zones, NPC.GetHullRadius(anchor), immune(anchor))
                            )
                        then
                            return_targets = return_targets + 1
                            if score > destination_score then
                                destination, destination_score = u, score
                            end
                        end
                    end
                end
            end
        end
    end

    if replacement then
        if held then
            Rescue.fountain_note("handoff_delayed", anchor, replacement)
        elseif not ready then
            Rescue.fountain_note(anchor_block, anchor, replacement)
        elseif not destination then
            Rescue.fountain_note("no_safe_poof_target", anchor, replacement)
        else
            local turn = math.max(0, NPC.GetTimeToFace(anchor, destination) or 0)
            local latency = math.max(0, NetChannel.GetAvgLatency() or 0)
            if poof(anchor, destination, "mcl_anchor_swap") then
                local r = record(anchor)
                S.fountain_swap = {
                    outgoing = anchor,
                    incoming = replacement,
                    destination = destination,
                    ability = a, manual = r.manual,
                    confirm_at = r.until_at + turn + latency + 0.35,
                }
                S.anchor, S.anchor_arrival = replacement, nil
                r.recover_hold = nil
                S.farm_assign[index(replacement)] = nil
                Rescue.fountain_note("handoff_started", anchor, replacement, destination)
                return
            end
            Rescue.fountain_note("poof_order_blocked", anchor, replacement, destination)
        end
    end
    if not incoming and not held and candidate and destination and (candidate ~= destination or return_targets > 1) then
        recovery = { unit = candidate, manual = record(candidate).manual, expires = S.now + 35 }
        S.fountain_recovery = recovery
    end
    if recovery and not absent(recovery.unit) and distance(pos(recovery.unit), fountain) > home_radius then
        Rescue.continue_fountain_recovery(recovery, anchor, fountain)
    end
end

local function needs_rescue(u)
    if absent(u) then return false end
    local hp = Unit.hp_pct(u)
    if early_escape_destination(u, hp) then return true end
    if ui.save_shard:Get() and cc_rescue(u) then return true end
    local danger = Rescue.emergency_dig(u, hp)
        or (ui.save_shard:Get() and hp <= ui.save_shard_hp:Get())
        or ((Rescue.can_save_poof(u) or ui.save_tp:Get()) and hp <= ui.save_poof_hp:Get())
    return danger and threatened(u)
end
function Rescue.laguna_threatens(u)
    for _, entry in pairs(S.memory) do
        local enemy = entry.u
        if S.now - entry.at <= 2 and alive(enemy) and NPC.GetUnitName(enemy) == "npc_dota_hero_lina" then
            local spell = NPC.GetAbility(enemy, "lina_laguna_blade")
            if
                spell
                and Ability.GetLevel(spell) > 0
                and (Ability.IsInAbilityPhase(spell) or ((Ability.GetCooldown(spell) or 0) <= 2.3 and NPC.GetMana(enemy) >= (Ability.GetManaCost(
                    spell
                ) or 0)))
                and distance(pos(u), entry.pos) <= reach(enemy, spell) + 180
            then
                return true
            end
        end
    end
    return false
end

do
    local history_size, history_seconds = 640, 8
    local health_interval = 0.10
    local ethereal_modifier = "modifier_item_ethereal_blade_ethereal"
    local control_mask = (1 << M.MODIFIER_STATE_STUNNED)
        | (1 << M.MODIFIER_STATE_HEXED)
        | (1 << M.MODIFIER_STATE_ROOTED)
        | (1 << M.MODIFIER_STATE_SILENCED)
        | (1 << M.MODIFIER_STATE_MUTED)
        | (1 << M.MODIFIER_STATE_COMMAND_RESTRICTED)

    local function rescue_buffer()
        if not S.rescue_trace then
            S.rescue_trace =
                { events = {}, next = 1, marks = {}, sample_at = {}, health = {}, next_health_at = -math.huge }
        end
        return S.rescue_trace
    end

    local function unit_label(u)
        local r = record(u)
        if r then return string.format("#%d/%d", r.slot, index(u)) end
        if not u or not Entity.IsEntity(u) then return "unknown" end
        if Entity.IsNPC(u) then return string.format("%s/%d", NPC.GetUnitName(u), index(u)) end
        return tostring(index(u))
    end

    local function rescue_event(u, event, details, now)
        local trace = rescue_buffer()
        if trace.dumped then return end
        trace.events[trace.next] = {
            at = now or S.now,
            event = event,
            text = string.format(
                "%.2f %s meepo=%s %s",
                GameRules.GetDOTATime(false, false),
                event,
                unit_label(u),
                details
            ),
        }
        trace.next = trace.next % history_size + 1
    end

    local function observe_health(trace)
        trace.next_health_at = S.now + health_interval
        for _, u in ipairs(S.units) do
            if Entity.IsEntity(u) then
                local id = index(u)
                local hp, max_hp, is_alive = Entity.GetHealth(u), Entity.GetMaxHealth(u), Entity.IsAlive(u)
                local prior = trace.health[id]
                if not prior or prior.unit ~= u then
                    prior = { unit = u }
                    trace.health[id] = prior
                elseif prior.alive and (not is_alive or hp < prior.hp) then
                    rescue_event(
                        u,
                        is_alive and "observed_hp_loss" or "observed_death",
                        string.format(
                            "hp_before=%d hp_after=%d max_hp_before=%d max_hp_after=%d interval=%.2fs",
                            prior.hp,
                            hp,
                            prior.max_hp,
                            max_hp,
                            S.now - prior.at
                        )
                    )
                end
                prior.hp, prior.max_hp, prior.alive, prior.at = hp, max_hp, is_alive, S.now
            end
        end
    end

    function Trace.rescue_change(u, event, key, details)
        if not record(u) then return end
        local marks = rescue_buffer().marks
        local id = event .. "/" .. index(u)
        local prior = marks[id]
        if prior and prior.key == key and S.now <= prior.at + 0.6 then
            prior.at = S.now
            return
        end
        marks[id] = { key = key, at = S.now }
        rescue_event(u, event, details)
    end

    function Trace.rescue_order(u, origin, kind, ability, tag, target, point)
        local reservation = "unavailable"
        if tag == "mcl_join" or tag == "mcl_damage" then reservation = record(u).rescue_reserve or reservation end
        local position = point and string.format("%.0f,%.0f", point.x, point.y) or "none"
        rescue_event(
            u,
            "order",
            string.format(
                "origin=%s order=%s ability=%s decision=%s target=%s point=%s hp=%.0f%% reserve=%s",
                origin,
                tostring(kind),
                ability or "none",
                tag or "none",
                unit_label(target),
                position,
                Unit.hp_pct(u),
                reservation
            )
        )
    end

    function Trace.rescue_threat(u, threat, impact)
        local name, source = threat.name or "unknown", unit_label(threat.source)
        Trace.rescue_change(
            u,
            "incoming",
            name .. "/" .. source,
            string.format(
                "spell=%s source=%s impact_in=%.2fs targeted=%s",
                name,
                source,
                impact - S.now,
                tostring(threat.targeted == true)
            )
        )
    end

    local function ability_status(a, mana, item)
        if not a or Ability.IsHidden(a) or (not item and Ability.GetLevel(a) <= 0) then return "unavailable" end
        if Ability.IsInAbilityPhase(a) or Ability.IsChannelling(a) then return "casting" end
        local cooldown = Ability.GetCooldown(a) or 0
        if cooldown > 0 then return string.format("cd:%.2fs", cooldown) end
        if not Ability.IsActivated(a) then return "inactive" end
        if mana < (Ability.GetManaCost(a) or 0) then return "no_mana" end
        return "ready"
    end

    local function control_modifiers(u)
        local active = {}
        for _, modifier in ipairs(NPC.GetModifiers(u) or EMPTY) do
            local bits, name = Modifier.GetState(modifier), Modifier.GetName(modifier)
            if (bits and (bits & control_mask) ~= 0) or name == K.MOD_DUEL then
                local left = (Modifier.GetDieTime(modifier) or 0) - S.now
                active[#active + 1] =
                    string.format("%s:%s", name, left > 0 and string.format("%.2fs", left) or "unknown")
            end
        end
        return #active > 0 and table.concat(active, ",") or "none"
    end

    function Trace.rescue_modifier(u, modifier)
        if not record(u) then return end
        local bits, name = Modifier.GetState(modifier), Modifier.GetName(modifier)
        if
            (bits and (bits & control_mask) ~= 0)
            or name == K.MOD_DUEL
            or name == K.MOD_DIG
            or name == ethereal_modifier
            or name == K.MOD_TP[1]
        then
            local now = GameRules.GetGameTime()
            local left = (Modifier.GetDieTime(modifier) or 0) - now
            rescue_event(
                u,
                "modifier_applied",
                string.format(
                    "name=%s source=%s duration_left=%s",
                    name,
                    unit_label(Modifier.GetCaster(modifier)),
                    left > 0 and string.format("%.2fs", left) or "unknown"
                ),
                now
            )
            if name == K.MOD_DIG then
                Log.Write(
                    string.format(
                        "[OpenAI Five] Dig %.2f entered meepo=%s hp=%.0f%%",
                        GameRules.GetDOTATime(false, false),
                        unit_label(u),
                        Unit.hp_pct(u)
                    )
                )
            end
        end
    end

    function Trace.escape_status(u, selected, early_anchor)
        if not selected then return "idle" end
        if not Rescue.can_save_poof(u) then return "disabled" end
        local dest = early_anchor or Rescue.escape_anchor(u) or retreat_destination(u, true)
        local label = dest and unit_label(dest) or "no_safe_target"
        if not commandable(u) then return "controlled/" .. label end
        if state(u, M.MODIFIER_STATE_ROOTED) then return "rooted/" .. label end
        return label
    end
    function Trace.rescue_sample(u, r, hp, rate, combo, selected, early_anchor, dig, escaping)
        local trace, id = rescue_buffer(), index(u)
        if S.now < (trace.sample_at[id] or -math.huge) then return end
        trace.sample_at[id] = S.now + 0.25
        local enemies, here = {}, pos(u)
        for _, e in ipairs(S.enemies) do
            local d = distance(here, e.pos)
            if d <= 1250 and Entity.IsEntity(e.u) then
                enemies[#enemies + 1] = string.format("%s:%.0f", NPC.GetUnitName(e.u), d)
            end
        end
        if #enemies == 0 and not (combo or selected or Unit.is_saving(u, S.now) or (r.hurt and S.now - r.hurt < 2)) then
            return
        end
        local mana = NPC.GetMana(u)
        local a, dig_ability = NPC.GetAbility(u, K.POOF), NPC.GetAbility(u, K.DIG)
        local tp = NPC.GetItemByIndex(u, 15)
        if tp and Ability.GetName(tp) ~= K.TP then tp = nil end
        local ether = NPC.HasModifier(u, ethereal_modifier)
        rescue_event(
            u,
            "state",
            string.format(
                "hp=%d/%d(%.0f%%) loss=%.1f%%/s mana=%.0f poof=%s dig=%s tp=%s charges=%d "
                    .. "commandable=%s busy=%s control=%s ethereal=%s enemies=%s pos=%.0f,%.0f "
                    .. "save_selected=%s dig_candidate=%s early_target=%s dodging=%s combo=%s anchor=%s recovering=%s "
                    .. "hold=%.2fs external=%.2fs mirror_soon=%.0f arrival_risk=%.1f%% escape=%s shard_guard=%s",
                Entity.GetHealth(u),
                Entity.GetMaxHealth(u),
                hp,
                rate,
                mana,
                ability_status(a, mana),
                ability_status(dig_ability, mana),
                ability_status(tp, mana, true),
                tp and Item.GetCurrentCharges(tp) or 0,
                tostring(commandable(u)),
                tostring(busy(u)),
                control_modifiers(u),
                tostring(ether),
                #enemies > 0 and table.concat(enemies, ",") or "none",
                here.x,
                here.y,
                tostring(selected),
                tostring(dig ~= nil),
                unit_label(early_anchor),
                tostring(not not escaping),
                tostring(combo),
                tostring(Unit.is_anchor(u)),
                tostring(not not Unit.is_saving(u, S.now)),
                math.max(0, r.until_at - S.now),
                math.max(0, (r.external_until or S.now) - S.now),
                r.forecast and r.forecast.mirror_damage or 0,
                r.forecast and r.forecast.mirror_arrival or 0,
                Trace.escape_status(u, selected, early_anchor),
                tostring(r.shard_guard == S.now)
            )
        )
    end

    function Trace.rescue_hit(d, killed)
        local u = d.target
        if not record(u) then return end
        local a = d.ability
        local ability = a and Entity.IsEntity(a) and Entity.IsAbility(a) and Ability.GetName(a) or "unknown"
        local details = string.format("source=%s ability=%s", unit_label(d.source), ability)
        if killed then
            local trace = rescue_buffer()
            trace.kill_events = (trace.kill_events or 0) + 1
        else
            details = details
                .. string.format(
                    " damage=%.1f hp_read=%d ethereal=%s",
                    d.damage or 0,
                    Entity.GetHealth(u),
                    tostring(NPC.HasModifier(u, ethereal_modifier))
                )
        end
        rescue_event(u, killed and "kill_event" or "damage", details, GameRules.GetGameTime())
    end

    function Trace.update_rescue_trace(main)
        local trace = rescue_buffer()
        local main_alive = alive(main)
        if main_alive and trace.dumped then
            S.rescue_trace = nil
            trace = rescue_buffer()
        end
        local just_died = not main_alive and trace.seen_alive and not trace.dead_at
        if not trace.dumped and (just_died or S.now >= trace.next_health_at) then observe_health(trace) end
        if main_alive then
            trace.seen_alive, trace.dead_at = true, nil
            return
        end
        if trace.dumped or not (trace.seen_alive or trace.kill_events) then return end
        if not trace.dead_at then
            trace.dead_at, trace.dead_match_time = S.now, GameRules.GetDOTATime(false, false)
        end
        if S.now < trace.dead_at + 0.25 then return end
        trace.dumped = true
        Log.Write(
            string.format(
                "[OpenAI Five] Rescue begin %.2f match=%s anchor=%s dodger=%s "
                    .. "poof_save=%s poof_hp=%d dig_save=%s dig_hp=%d tp_save=%s kill_events=%d",
                trace.dead_match_time,
                tostring(GameRules.GetMatchID()),
                unit_label(S.anchor),
                tostring(ui.dodger:Get()),
                tostring(ui.save_poof:Get()),
                ui.save_poof_hp:Get(),
                tostring(ui.save_dig:Get()),
                ui.save_dig_hp:Get(),
                tostring(ui.save_tp:Get()),
                trace.kill_events or 0
            )
        )
        local count = #trace.events
        local first = count == history_size and trace.next or 1
        local health_observations, damage_events = 0, 0
        for offset = 0, count - 1 do
            local entry = trace.events[(first + offset - 1) % history_size + 1]
            if entry.at >= trace.dead_at - history_seconds then
                if entry.event == "observed_hp_loss" or entry.event == "observed_death" then
                    health_observations = health_observations + 1
                elseif entry.event == "damage" then
                    damage_events = damage_events + 1
                end
                Log.Write("[OpenAI Five] Rescue " .. entry.text)
            end
        end
        Log.Write(
            string.format(
                "[OpenAI Five] Rescue sources observed_health=%d damage_events=%d",
                health_observations,
                damage_events
            )
        )
        Log.Write("[OpenAI Five] Rescue end")
    end
end

function Rescue.shard_helper(u)
    local best, best_score
    for _, helper in ipairs(S.units) do
        if helper ~= u and not Unit.is_anchor(helper) and free(helper, nil, true)
            and not Rescue.after_shard(helper, record(helper)) then
            local r, helper_hp = record(helper), Unit.hp_pct(helper)
            local back_to_support = r.recover_hold
                and not r.recover_hp
                and not r.save_landing
                and r.save_until <= S.now
                and helper_hp >= 65
            local helper_floor = helper_hp - (r.forecast and r.forecast.loss or 0)
            if
                (back_to_support or not Unit.is_saving(helper, S.now))
                and helper_floor >= math.max(40, ui.save_shard_hp:Get() + 8)
            then
                local ab = NPC.GetAbility(helper, K.CARRY)
                if
                    castable(helper, ab)
                    and (Ability.GetBehavior(ab) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) ~= 0
                    and distance(pos(helper), pos(u)) <= reach(helper, ab)
                then
                    local score = (helper_hp + helper_floor) * 0.5 - distance(pos(helper), pos(u)) * 0.03
                    local f = r.forecast
                    if f and (f.control or math.huge) <= 0.65 then score = score - 100 end
                    if r.hurt and S.now - r.hurt < 0.5 then
                        score = score - math.min(25, recent_health_loss(helper, helper_hp) * 0.5)
                    end
                    if not best or score > best_score then
                        best, best_score = helper, score
                    end
                end
            end
        end
    end
    return best
end

function Rescue.shard_retry(r)
    return r and r.shard_retry_until and S.now < r.shard_retry_until and not manually_controlled(r)
end
function Rescue.shard_patient(u, r)
    return r and not r.carry and (not r.escape_cast or (type(r.escape_cast) == "table" and r.escape_cast.saving)) and not absent(u)
        and not Unit.teleporting(u) and not Rescue.dig_busy(u, r)
end

function Rescue.guard_shard()
    local previous = record(S.shard_helper)
    if previous then previous.shard_guard = nil end
    S.shard_danger, S.shard_helper = nil, nil
    if not ui.save_shard:Get() then return end
    local lowest
    for _, u in ipairs(S.units) do
        local r = record(u)
        if Rescue.shard_patient(u, r) and enemy_at(pos(u), 1100, true) then
            local hp = Unit.hp_pct(u)
            local loss = recent_health_loss(u, hp)
            local incoming = r.forecast and (r.forecast.soon + (r.forecast.mirror_arrival or 0)) or 0
            local score = hp - loss * 0.45 - incoming
            local standby = r.escape_cast and r.escape_cast.saving
            local pending = standby or Rescue.shard_retry(r)
            if (not lowest or score < lowest) and (pending or cc_rescue(u)
                or ((loss > 0 or incoming > 0) and Rescue.shard_risk(u, hp, 12) and not Rescue.defer_pickup(u, hp))) then
                local helper = Rescue.shard_helper(u)
                if helper then
                    lowest, S.shard_danger, S.shard_helper = score, u, helper
                end
            end
        end
    end
    if S.shard_helper then
        S.fling_pair = nil
        record(S.shard_helper).shard_guard = S.now
    end
end

function Rescue.finish_shard_guard()
    local helper, patient = S.shard_helper, S.shard_danger
    if not helper then return end
    if not Rescue.shard_patient(patient, record(patient)) or not free(helper, nil, true)
        or Unit.is_saving(helper, S.now) then
        Rescue.guard_shard()
    end
    if S.shard_helper then Combat.stop_chase(S.shard_helper, true) end
end

function Rescue.last_anchor_poof(u, hp)
    if not ui.smart:Get() or hp <= 0 or hp > ui.save_poof_hp:Get()
        or not Rescue.can_save_poof(u) or not free(u, nil, true) then return false end
    local r = record(u)
    local after_hex = r.hex_recovery and S.now <= r.hex_recovery
    local burst = r.burst_eta and r.burst_eta <= 1.10
    if hp > 18 and not after_hex and not burst then return false end
    if manually_controlled(r) or r.escape_cast or r.combat_poof or r.precast or r.carry
        or S.now < (r.last_chance_retry or -math.huge) then return false end
    local anchor = Rescue.escape_anchor(u)
    if not anchor then return false end
    local a = NPC.GetAbility(u, K.POOF)
    if not a or Ability.GetLevel(a) < 1 or not castable(u, a) then
        if ui.rescue_trace:Get() then
            local why = NPC.IsSilenced(u) and "silenced" or "unavailable"
            Trace.rescue_change(u, "last_anchor_blocked", why, "reason=" .. why)
        end
        return false
    end
    if Rescue.poof_window(u, a, hp, nil, false, anchor) then return false end
    local skill, point = prepare_poof(u, anchor, "mcl_escape", true, true)
    if not skill then return false end
    r.last_chance_retry = S.now + 0.25
    if not send_poof(u, anchor, "mcl_escape", skill, point) then return false end
    if ui.rescue_trace:Get() then
        Trace.rescue_change(u, "last_anchor_poof", tostring(index(anchor)),
            string.format("target=%d hp=%.0f%% reason=%s", index(anchor), hp,
                after_hex and "after_hex" or burst and "burst" or "critical"))
    end
    return true
end

function Rescue.hex_defense(u, hp, dest, dig, carrier)
    local enemy = Rescue.hex_threat(u, true)
    if not enemy or not free(u, nil, true) then return false end
    local r = record(u)
    local loss = recent_health_loss(u, hp)
    local incoming = r.forecast and r.forecast.soon or 0
    local danger = hp <= math.max(ui.save_poof_hp:Get(), ui.save_dig_hp:Get())
        or hp - math.max(loss * 0.75, incoming) <= ui.save_dig_hp:Get()
        or (carrier and hp < 85 and (loss >= 10 or incoming >= 8 or (hp <= 72 and r.hurt and S.now - r.hurt < 0.55)))
    if ui.rescue_trace:Get() then
        Trace.rescue_change(u, "hex_risk", tostring(index(enemy)) .. "/" .. tostring(not not danger),
            string.format("source=%d hp=%.0f%% carrier=%s", index(enemy), hp, tostring(not not carrier)))
    end
    local early = dest and hp <= math.min(80, ui.save_poof_hp:Get() + 44)
        and (loss >= 8 or incoming >= 8)
    if not danger and not early then return false end
    if danger and not dig and ui.save_dig:Get() and not NPC.IsSilenced(u) and not state(u, M.MODIFIER_STATE_ROOTED)
        and Rescue.save_actions.dig.use(u) then return true end
    if dest and ui.save_bkb:Get() and Rescue.save_actions.poof.check(u, dest)
        and Rescue.save_actions.bkb.use(u, "hex_before_poof") then
        r.hex_escape = S.now + 0.65
        return true
    end
    if ui.save_shard:Get() and not r.escape_cast and cc_rescue(u) then
        local helper = Rescue.shard_helper(u)
        if helper and pickup(helper, u, "save") then return true end
    end
    return false
end

local function save_one(u, early_anchor, dig, carrier)
    local hp = Unit.hp_pct(u)
    local escape_thr = ui.save_poof_hp:Get()
    local escape_to = early_anchor
    if not escape_to and hp <= escape_thr and Rescue.can_save_poof(u) then
        escape_to = Rescue.escape_anchor(u) or retreat_destination(u, true)
    end
    local r = record(u)
    if r.escape_cast then return false end
    if ui.save_shard:Get() and Rescue.shard_retry(r) and not Rescue.dig_busy(u, r) then
        local helper = Rescue.shard_helper(u)
        if helper and pickup(helper, u, "save") then
            r.shard_retry_until = nil
            return true
        end
    end
    local after_hex = r.hex_recovery and S.now <= r.hex_recovery and not manually_controlled(r)
    local hex = (escape_to or carrier) and Rescue.hex_threat(u, true)
    local forecast = record(u).forecast
    local critical = dig
        and ui.smart:Get()
        and hp - Rescue.ice_floor(u) <= math.max(Rescue.dig_rate(record(u), hp) * 0.45, forecast and forecast.soon or 0)
    if
        dig
        and escape_to
        and not hex
        and not critical
        and not Windguild.early_dig(record(u))
        and not enemy_at(pos(u), 620)
        and (not forecast or hp - forecast.before_poof > 16)
    then
        local a = NPC.GetAbility(u, K.POOF)
        if
            a
            and hp - recent_health_loss(u, hp) * (poof_time(a) + 0.2) > 16
            and Rescue.save_actions.poof.use(u, escape_to)
        then
            return true
        end
    end
    local silenced = NPC.IsSilenced(u)
    local blocked = silenced or state(u, M.MODIFIER_STATE_ROOTED)
    local interrupted = silenced and (r.silence_retry or -math.huge) > S.now and enemy_at(pos(u), 1200, true)
    if dig and not blocked and dig_threat(u) and Rescue.save_actions.dig.use(u) then return true end
    local urgent_shard = r.burst_eta and r.burst_eta <= 0.65 or (after_hex and not commandable(u))
    if urgent_shard and ui.save_shard:Get() and not manually_controlled(r)
        and not r.combat_poof and not r.precast and cc_rescue(u) then
        local helper = Rescue.shard_helper(u)
        if helper and pickup(helper, u, "save") then return true end
        if not helper and ui.rescue_trace:Get() then
            Trace.rescue_change(u, "shard_wait", "no_helper", "reason=no_ready_helper_in_range")
        end
    end
    if after_hex and not blocked and not hex and escape_to and escape_to == S.anchor then
        if Rescue.save_actions.poof.use(u, escape_to) or Rescue.last_anchor_poof(u, hp) then return true end
    end
    if
        (interrupted or (blocked and (dig or escape_to)) or needs_dispel(u, hp, escape_thr))
        and Rescue.save_actions.disperser.use(u)
    then
        return true
    end
    if
        ui.save_bkb:Get()
        and not immune(u)
        and (interrupted or hp <= math.max(escape_thr, ui.save_dig_hp:Get()))
        and blocked and (r.dispel_until or -math.huge) <= S.now
        and (interrupted or enemy_at(pos(u), 950))
        and Rescue.save_actions.bkb.use(u, "dispel")
    then
        return true
    end
    if silenced and ui.rescue_trace:Get() then
        local why = (r.dispel_until or -math.huge) > S.now and "pending" or "unavailable"
        Trace.rescue_change(u, "silence", why, "dispel=" .. why .. " hp=" .. math.floor(hp))
    end
    if hex and not blocked and Rescue.hex_defense(u, hp, escape_to, dig, carrier) then return true end
    if escape_to and Rescue.save_actions.poof.use(u, escape_to) then return true end
    if not record(u).escape_cast and ui.save_shard:Get() and (hp <= ui.save_shard_hp:Get() or cc_rescue(u)) then
        local best = Rescue.shard_helper(u)
        if best and pickup(best, u, "save") then return true end
    end
    if hp <= escape_thr then
        local no_real_threat = not real_kill_threat(u) and has_regen(u) and hp > 30
        if not no_real_threat then
            if Rescue.can_save_poof(u) then
                local anchor = retreat_destination(u, true, nil, escape_to)
                if anchor and Rescue.save_actions.poof.use(u, anchor) then return true end
            end
        end
    end
    if Rescue.last_anchor_poof(u, hp) then return true end
    local enemy = enemy_at(pos(u), 850)
    if enemy and hp <= math.max(escape_thr, ui.save_dig_hp:Get()) then
        if
            ui.save_tools:Get("pike")
            and not immune(enemy)
            and not NPC.IsLinkensProtected(enemy)
            and use_item(u, "item_hurricane_pike", enemy, nil, false, "mcl_pike", true)
        then
            return true
        end
        if ui.save_tools:Get("eblade") and not state(u, M.MODIFIER_STATE_ATTACK_IMMUNE) then
            if Rescue.laguna_threatens(u) then
                report_block(u, "mc_capture_laguna_risk")
            else
                for _, helper in ipairs(S.units) do
                    if use_item(helper, "item_ethereal_blade", u, nil, false, "mcl_save_ethereal", true) then
                        if ui.capture:Get() then
                            record(u).capture_event = { key = "mc_capture_ethereal", until_at = S.now + 2.2 }
                        end
                        return true
                    end
                end
            end
        end
    end
    if enemy and hp <= math.max(escape_thr, ui.save_dig_hp:Get())
        and ui.save_tools:Get("net") and net_at(S.units, enemy, pos(enemy), "mcl_save_net", true) then return true end
    if hp <= escape_thr and ui.save_tp:Get() and (r.dispel_until or -math.huge) <= S.now
        and (real_kill_threat(u) or not has_regen(u) or hp <= 30) then
        return tp_home(u)
    end
    return false
end
function DodgeStats.reset()
    S.dx = nil
    for _, r in pairs(S.records) do
        r.dx_last, r.dx_watch = nil, nil
    end
end
ui.dx:SetCallback(function()
    DodgeStats.reset()
    Controls.sync_menu()
end)

function DodgeStats.allowed(name)
    local label = DodgeStats.names[name]
    return not label or ui.dx_rules:Get(label)
end

function DodgeStats.add(r, key, spell, detail, note)
    if not ui.dx:Get() then return end
    local d = S.dx
    if not d then
        d = { events = {}, total = 0, orders = 0, exits = 0, hits = 0 }
        S.dx = d
    end
    d.total = d.total + 1
    if key == "mc_dx_exit" then d.exits = d.exits + 1 end
    if key == "mc_dx_hit" then d.hits = d.hits + 1 end
    local slot = r and ("#" .. r.slot) or "*"
    local title = DodgeStats.names[spell] or spell or L("mc_dx_unknown")
    title = title:gsub("^npc_dota_hero_", "")
    local stamp = GameRules.GetDOTATime(false, false)
    local line = string.format("%s  %s  %s%s", slot, title, L(key), note or "")
    d.events[(d.total - 1) % 64 + 1] = {
        at = S.now,
        text = line,
        key = key,
        log = string.format("%.2f %s %s", stamp, line, detail or ""),
    }
end

function DodgeStats.summary(d)
    return string.format(L("mc_dx_title"), d.orders, d.exits, d.hits > 0 and tostring(d.hits) or "?")
end

function DodgeStats.report()
    if not ui.dx:Get() then return end
    local d = S.dx
    if not d then
        Render.CenteredNotification(L("mc_dx_empty"), 2)
        return
    end
    Log.Write("[OpenAI Five] Dodge 2.0 " .. DodgeStats.summary(d))
    for i = math.max(1, d.total - 63), d.total do
        Log.Write("[OpenAI Five] " .. d.events[(i - 1) % 64 + 1].log)
    end
    Render.CenteredNotification("OpenAI Five | debug.log", 2)
end

function DodgeStats.hit(data, killed)
    local r = record(data.target)
    if not r then return end
    local a, source = data.ability, data.source
    local name = a and Entity.IsEntity(a) and Entity.IsAbility(a) and Ability.GetName(a)
    local caster = source and Entity.IsEntity(source) and Entity.IsNPC(source) and NPC.GetUnitName(source) or nil
    if not killed and (data.damage or 0) <= 0 then return end
    if S.wg_audit and (killed or name or (data.damage or 0) >= 100 or (caster and NPC.IsTower(source))) then
        Windguild.event(
            r,
            killed and "death" or "hit",
            string.format(
                "spell=%s source=%s damage=%.1f hp_read=%.0f sample_age=%.3f",
                name or "-",
                caster or "-",
                data.damage or 0,
                Entity.GetHealth(data.target),
                r.wg_test_at and GlobalVars.GetCurTime() - r.wg_test_at or -1
            )
        )
    end
    if not killed and not name then return end
    if killed then r.dx_kill = S.now end
    DodgeStats.add(
        r,
        killed and "mc_dx_dead" or "mc_dx_hit",
        name or caster,
        "source=" .. (caster or "?"),
        not killed and string.format(" %.0f", data.damage) or ""
    )
end

DodgeStats.actions = {
    walk = "mc_dx_walk",
    cosmic_step = "mc_dx_walk",
    leave_trap = "mc_dx_walk",
    dispel = "mc_dx_dispel",
    blink_order = "mc_dodge_blink",
    force_order = "mc_dodge_force",
    bkb_order = "mc_dodge_bkb",
    dig_order = "mc_dodge_dig",
    cancel_poof = "mc_dx_cancel",
    hold_saves = "mc_dx_hold",
    busy_or_yielding = "mc_dx_busy",
    control_or_carry = "mc_dx_control",
}
function DodgeStats.decision(r, threat, info, choice)
    local key = DodgeStats.actions[choice]
    if not key then
        if threat.warning then
            key = "mc_dx_warn"
        elseif info.time_left < 0 then
            key = "mc_dx_late"
        elseif info.blink == "waiting_window" or info.dig == "waiting_window" then
            key = "mc_dx_wait"
        elseif info.walk == "rooted" then
            key = "mc_dx_root"
        elseif info.walk == "exit_outside_budget" then
            key = "mc_dx_far"
        elseif info.walk == "no_safe_point" then
            key = "mc_dx_pos"
        else
            key = "mc_dx_block"
        end
    end
    local prev = r.dx_last
    local issued = r.dodge and r.dodge.issued_at == S.now and r.dodge.threat == threat
    if issued then
        if r.dodge.point and not threat.targeted and not threat.warning then
            r.dx_watch = {
                zone = threat,
                revision = threat.aim_revision,
                deadline = S.now + math.min(2, math.max(0, info.time_left)),
            }
        end
    elseif prev and prev.threat == threat and prev.key == key and prev.rev == threat.aim_revision then
        return
    end
    r.dx_last = { threat = threat, key = key, rev = threat.aim_revision }
    DodgeStats.add(
        r,
        key,
        threat.name,
        string.format(
            "decision=%s t=%.3f hp_after=%.0f%% dmg=%.0f order=%s walk=%s budget=%.0f blink=%s cd=%.2f dig=%s cd=%.2f need=%.2f",
            choice,
            info.time_left,
            info.projected_hp,
            info.damage,
            info.order,
            info.walk,
            info.walk_budget,
            info.blink,
            info.blink_cd,
            info.dig,
            info.dig_cd,
            info.dig_needed
        ),
        string.format("  %.2f s", math.max(0, info.time_left))
    )
    if issued then S.dx.orders = S.dx.orders + 1 end
end

function DodgeStats.check_exit(u, r, zones)
    local watch = r.dx_watch
    local zone = watch.zone
    if S.now <= watch.deadline and zone.aim_revision == watch.revision and not absent(u) then
        for _, z in ipairs(zones) do
            if z == zone then
                local gap = Dodge.clearance(z, pos(u), NPC.GetHullRadius(u))
                if gap < 0 then return end
                DodgeStats.add(r, "mc_dx_exit", z.name, string.format("clearance=%.1f", gap))
                break
            end
        end
    end
    r.dx_watch = nil
end

Dodge.spells = {
    npc_dota_hero_earthshaker = {
        {
            name = "earthshaker_fissure",
            label = "Fissure",
            width = "fissure_radius",
            damage = "fissure_damage",
            disable = true,
        },
        {
            name = "earthshaker_enchant_totem",
            label = "Aftershock",
            circle = true,
            radius_from = "earthshaker_aftershock",
            width = "aftershock_range",
            damage = "aftershock_damage",
            disable = true,
        },
    },
    npc_dota_hero_queenofpain = {
        {
            name = "queenofpain_sonic_wave",
            label = "Sonic Wave",
            length = "distance",
            width = "starting_aoe",
            end_width = "final_aoe",
            speed = "speed",
            damage = "damage",
            pure = true,
            piercing = true,
            linear = "queen_sonic_wave",
        },
    },
    npc_dota_hero_lina = {
        {
            name = "lina_light_strike_array",
            label = "Light Strike Array",
            width = "light_strike_array_aoe",
            delay = "light_strike_array_delay_time",
            particle = "lina_spell_light_strike_array",
            damage = "light_strike_array_damage",
            disable = true,
        },
        {
            name = "lina_dragon_slave",
            label = "Dragon Slave",
            length = "dragon_slave_distance",
            width = "dragon_slave_width_initial",
            end_width = "dragon_slave_width_end",
            speed = "dragon_slave_speed",
            linear = "lina_spell_dragon_slave",
            damage = "dragon_slave_damage",
        },
        {
            name = "lina_laguna_blade",
            label = "Laguna Blade",
            targeted = true,
            damage = "damage",
            delay = "damage_delay",
            pierce_key = "pierce_immunity",
        },
    },
    npc_dota_hero_dark_willow = {
        { name = "dark_willow_terrorize", label = "Terrorize", width = "destination_radius", disable = true },
        {
            name = "dark_willow_bramble_maze",
            label = "Bramble Maze",
            width = "latch_range",
            damage = "damage_per_tick",
            delay = "latch_creation_delay",
            trap = "placement_duration",
            spread = "placement_range",
            particle = "dark_willow_bramble",
            disable = true,
        },
    },
    npc_dota_hero_legion_commander = {
        {
            name = "legion_commander_duel",
            label = "Duel",
            targeted = true,
            range_escape = true,
            piercing = true,
            disable = true,
        },
        {
            name = "legion_commander_overwhelming_odds",
            label = "Overwhelming Odds",
            circle = true,
            width = "radius",
            damage = "damage",
            per_hero = "damage_per_hero",
        },
    },
    npc_dota_hero_jakiro = {
        {
            name = "jakiro_ice_path",
            label = "Ice Path",
            width = "path_radius",
            delay = "path_delay",
            linger = "path_duration",
            disable = true,
        },
    },
    npc_dota_hero_lion = {
        {
            name = "lion_impale",
            label = "Earth Spike",
            width = "width",
            speed = "speed",
            pierce_key = "pierces_immunity",
            linear = "lion_spell_impale",
            disable = true,
        },
    },
    npc_dota_hero_bex = {
        {
            name = "bex_cosmic_horrors",
            label = "Cosmic Horrors",
            ground_aim = true,
            width = "impact_radius",
            delay = "projectile_travel_time",
            damage = "impact_damage",
            disable = true,
            particle = "bex_cosmic_horrors",
            fallback_width = 275,
            fallback_delay = 0.75,
        },
        {
            name = "bex_howling_mass",
            label = "The Howling Mass",
            circle = true,
            width = "damage_radius",
            damage = "damage_per_second",
            linger = "duration",
            disable = true,
            particle = "bex_howling_mass",
            fallback_width = 250,
            fallback_delay = 0.0,
        },
    },
    npc_dota_neutral_radigull = {
        {
            name = "radigull_eggstremism",
            label = "Eggtremism",
            circle = true,
            fixed_width = 400,
            delay = "fuse_duration",
            damage = "damage",
            disable = true,
            fallback_width = 400,
            fallback_delay = 2.5,
        },
    },
    npc_dota_neutral_eimermole_foreman = {
        {
            name = "eimermole_miners_slam",
            label = "Miner's Slam",
            circle = true,
            width = "radius",
            damage = "damage",
            fallback_width = 300,
            fallback_delay = 0,
        },
    },
    npc_dota_neutral_ogre_seal = {
        {
            name = "ogre_seal_flop",
            label = "Seal Flop",
            circle = true,
            fixed_width = 675,
            damage = "flop_damage",
            fallback_width = 675,
            fallback_delay = 0.8,
        },
    },
    npc_dota_neutral_ogre_mauler = {
        {
            name = "ogre_bruiser_ogre_smash",
            label = "Ogre Smash",
            circle = true,
            width = "radius",
            damage = "damage",
            disable = true,
            fallback_width = 230,
            fallback_delay = 0,
        },
    },
}
Dodge.angles = { 0, 0.5, -0.5, 1, -1, 1.5, -1.5, math.pi }
function Dodge.effect_name(d)
    local asset = d.fullName and d.fullName ~= "" and d.fullName or d.name or ""
    return ((asset:match("([^/]+)$") or asset):gsub("%.vpcf_c$", ""):gsub("%.vpcf$", ""))
end
Dodge.zoned_spells = {}
Dodge.linear_rules = {}
Dodge.particle_rules = {}
for _, rules in pairs(Dodge.spells) do
    for _, rule in ipairs(rules) do
        Dodge.zoned_spells[rule.name] = true
        if rule.name == "bex_cosmic_horrors" then Dodge.cosmic_rule = rule end
        if rule.linear then Dodge.linear_rules[rule.linear] = rule end
        if rule.particle then Dodge.particle_rules[rule.particle] = rule end
    end
end

function Dodge.zone(a, caster, rule, release_at, length)
    local range = reach(caster, a)
    local radius_spell = a
    if range <= 0 and not rule.circle then range = Windguild.number("GetEffectiveCastRange", a, 6000) end
    if rule.radius_from then
        radius_spell = NPC.GetAbility(caster, rule.radius_from)
        if not radius_spell or Ability.GetLevel(radius_spell) <= 0 then return end
    end
    local width = rule.fixed_width or (rule.targeted and range + 300 or special(radius_spell, rule.width))
    length = length or (rule.length and special(a, rule.length) or range)
    if width <= 0 and not rule.targeted then
        local key = (rule.circle or rule.ground_aim or rule.particle) and "GetAOERadius" or "GetStartWidth"
        width = Windguild.number(key, radius_spell, 2000)
    end
    if length <= 0 and rule.linear then length = Windguild.number("GetLinearProjectileLength", a, 6000) end
    if rule.ground_aim or rule.fallback_width then
        if width <= 0 then width = rule.fallback_width or 275 end
        if length <= 0 and rule.ground_aim then length = 900 end
    end
    if rule.circle or rule.targeted then length = 1 end
    if width <= 0 or length <= 0 then return end
    local delay = rule.delay and special(a, rule.delay) or 0
    if rule.delay and delay <= 0 then delay = Windguild.number("GetImpactDelay", a, 5) end
    local speed = rule.speed and special(a, rule.speed) or 0
    if rule.speed and speed <= 0 then speed = Windguild.number("GetLinearProjectileSpeed", a, 6000) end
    if (rule.ground_aim or rule.fallback_delay) and delay <= 0 then delay = rule.fallback_delay or 0.75 end
    local end_width = rule.end_width and special(a, rule.end_width) or width
    return {
        name = rule.name,
        label = rule.label,
        width = width,
        length = length,
        end_width = end_width > 0 and end_width or width,
        speed = speed,
        delay = delay,
        linger = rule.linger and math.max(0.16, special(a, rule.linger)) or 0.16,
        piercing = rule.piercing or (rule.pierce_key and special(a, rule.pierce_key) > 0),
        release_at = release_at,
        circle = rule.circle or rule.targeted,
        targeted = rule.targeted,
        ground_aim = rule.ground_aim,
        min_range = rule.ground_aim and special(a, "min_range") or 0,
        range_escape = rule.range_escape,
        trap = rule.trap,
        source = caster,
        range = range,
        pure = rule.pure,
        damage = rule.damage and special(radius_spell, rule.damage) or 0,
        per_hero = rule.per_hero and special(a, rule.per_hero) or 0,
        disable = rule.disable,
    }
end

function Dodge.cast_target(zone)
    local best, score
    for _, u in ipairs(S.units) do
        if not absent(u) then
            local here = pos(u)
            local x, y = here.x - zone.origin.x, here.y - zone.origin.y
            local d = math.sqrt(x * x + y * y)
            local ahead = x * zone.fx + y * zone.fy
            local off = d - ahead
            if d <= zone.range + 85 and off <= math.max(22, d * 0.10) then
                local quality = off * 6 + d * 0.06
                if not best or quality < score then
                    best, score = u, quality
                end
            end
        end
    end
    return best
end

function Dodge.echo(enemy, origin, zones)
    local a = NPC.GetAbility(enemy, "earthshaker_echo_slam")
    local echo = S.echo_watch
    if not echo or echo.enemy ~= enemy then
        echo = { enemy = enemy }
        S.echo_watch = echo
    end
    local jumped = echo.pos and S.now - echo.at <= 0.22 and distance(origin, echo.pos) >= 430
    echo.pos, echo.at = origin, S.now
    if not a or not castable(enemy, a) then
        echo.zone = nil
        return
    end
    local radius = special(a, "echo_slam_damage_range")
    local count = 0
    for _, u in ipairs(S.units) do
        if not absent(u) and not immune(u) and distance(pos(u), origin) <= radius then count = count + 1 end
    end
    if count < 2 or radius <= 0 then
        echo.zone = nil
        return
    end
    local zone = echo.zone or { name = "earthshaker_echo_slam", label = "Echo Slam", circle = true, linger = 0.12 }
    echo.zone = zone
    if jumped then echo.jump_until = S.now + 0.18 end
    zone.warning = not echo.jump_until or S.now >= echo.jump_until
    zone.origin, zone.width, zone.source = origin, radius, enemy
    zone.impact = zone.warning and S.now + 0.78 or echo.jump_until
    zone.expires = zone.impact + zone.linger
    zone.disable = not zone.warning
    zone.damage = special(a, "echo_slam_initial_damage") + math.max(0, count - 1) * special(a, "echo_slam_echo_damage")
    zones[#zones + 1] = zone
end

function Dodge.astral_marks(zones)
    if not DodgeStats.allowed("void_spirit_astral_step") then return end
    for _, u in ipairs(S.units) do
        local r = record(u)
        local mod = r and not absent(u) and NPC.GetModifier(u, "modifier_void_spirit_astral_step_debuff")
        local impact = mod and Modifier.GetDieTime(mod)
        local ability = mod and Modifier.GetAbility(mod)
        local damage = ability and special(ability, "pop_damage") or 0
        if impact and impact > S.now and damage > 0 then
            local z = r.astral_mark or {
                name = "void_spirit_astral_step", label = "Astral Step", circle = true,
                targeted = true, target = u, marked = u, width = 1, linger = 0.05,
            }
            z.origin, z.source, z.damage = pos(u), Modifier.GetCaster(mod), damage
            z.impact, z.expires = impact, impact + z.linger
            r.astral_mark = z
            zones[#zones + 1] = z
        elseif r then
            r.astral_mark = nil
        end
    end
end

function Dodge.crowns(zones)
    for _, u in ipairs(S.units) do
        local r = record(u)
        local mod = r and not absent(u) and NPC.GetModifier(u, "modifier_dark_willow_cursed_crown")
        local impact = mod and Modifier.GetDieTime(mod)
        if impact and impact > S.now and impact - S.now <= 1.65 then
            local radius = special(Modifier.GetAbility(mod), "stun_radius")
            if radius > 0 then
                local zone = r.dodge_crown
                    or {
                        name = "dark_willow_cursed_crown",
                        label = "Cursed Crown",
                        circle = true,
                        disable = true,
                        linger = 0.14,
                        marked = u,
                    }
                r.dodge_crown = zone
                zone.origin, zone.width, zone.impact, zone.expires = pos(u), radius, impact, impact + zone.linger
                zone.source = Modifier.GetCaster(mod)
                zones[#zones + 1] = zone
            end
        elseif r then
            r.dodge_crown = nil
        end
    end
end

function Dodge.scan_caster(unit, rules, neutral, casts, launched)
    if not rules then return end
    for _, rule in ipairs(rules) do
        local a = NPC.GetAbility(unit, rule.name)
        if a and not launched[a] and Ability.IsInAbilityPhase(a) then
            local zone = casts[a]
            if not zone or zone.released then
                zone = Dodge.zone(a, unit, rule, S.now + (Ability.GetCastPoint(a, true) or 0))
                if zone then casts[a] = zone end
            end
            if zone then
                local forward = Entity.GetRotation(unit):GetForward()
                zone.origin, zone.fx, zone.fy = pos(unit), forward.x, forward.y
                if zone.targeted then zone.target = Dodge.cast_target(zone) end
                zone.walk_only = neutral and ui.dx_neutral:Get()
                zone.observed_at = S.now
            end
        end
    end
end
function Dodge.zones()
    local casts = S.dodge_casts or {}
    S.dodge_casts = casts
    local launched = S.dodge_launched or EMPTY
    for a, expires in pairs(launched) do
        if S.now >= expires then launched[a] = nil end
    end
    local zones = S.dodge_zones
    Utils.clear_list(zones)
    for _, entry in ipairs(S.enemies) do
        local enemy = entry.u
        local hero = targetable(enemy) and NPC.GetUnitName(enemy)
        local rules = hero and Dodge.spells[hero]
        if hero == "npc_dota_hero_earthshaker" then Dodge.echo(enemy, pos(enemy), zones) end
        Dodge.scan_caster(enemy, rules, nil, casts, launched)
    end
    if S.now >= (S.neutral_scan_at or -math.huge) then
        local nearby = {}
        for _, u in ipairs(S.units) do
            if not absent(u) then
                for _, creep in ipairs(Entity.GetUnitsInRadius(u, 1500) or EMPTY) do
                    if Entity.GetTeamNum(creep) == Enum.TeamNum.TEAM_NEUTRAL then
                        local rules = Dodge.spells[NPC.GetUnitName(creep)]
                        if rules then nearby[creep] = rules end
                    end
                end
            end
        end
        S.neutral_casters, S.neutral_scan_at = nearby, S.now + 0.15
    end
    for creep, rules in pairs(S.neutral_casters or EMPTY) do
        if
            alive(creep)
            and not Entity.IsDormant(creep)
            and NPC.IsVisible(creep)
            and Entity.GetTeamNum(creep) == Enum.TeamNum.TEAM_NEUTRAL
        then
            Dodge.scan_caster(creep, rules, true, casts, launched)
        end
    end
    for a, zone in pairs(casts) do
        local travel = zone.speed > 0 and zone.length / zone.speed or 0
        if zone.observed_at ~= S.now and not zone.released then
            zone.released = true
            if not Entity.IsEntity(a) or (S.now + 0.13 < zone.release_at and (Ability.GetCooldown(a) or 0) <= 0.05) then
                casts[a] = nil
            else
                zone.release_at = math.min(S.now, zone.release_at)
            end
        end
        local keep_for = zone.trap and 1.55 or zone.delay + travel + zone.linger
        if casts[a] and S.now <= zone.release_at + keep_for then
            if zone.circle then
                zone.impact = zone.release_at + zone.delay
                zone.expires = zone.impact + zone.linger
            end
            if not zone.trap and (not zone.targeted or zone.target) then zones[#zones + 1] = zone end
        else
            casts[a] = nil
        end
    end
    for handle, zone in pairs(S.dodge_projectiles or EMPTY) do
        if S.now <= zone.expires then
            zones[#zones + 1] = zone
        else
            S.dodge_projectiles[handle] = nil
        end
    end
    for index, particle in pairs(S.dodge_particles or EMPTY) do
        if particle.center and not particle.zone and not particle.aim_zone then Dodge.set_circle(particle) end
        local zone = particle.zone
        if zone and S.now <= zone.expires then
            zones[#zones + 1] = zone
        elseif
            S.now
            > (zone and zone.expires or particle.aim_zone and particle.aim_zone.expires or particle.created + 0.8)
        then
            S.dodge_particles[index] = nil
        end
    end
    Dodge.crowns(zones)
    Dodge.astral_marks(zones)
    local keep = 0
    for _, zone in ipairs(zones) do
        if DodgeStats.allowed(zone.name) then
            keep = keep + 1
            zones[keep] = zone
        end
    end
    Utils.clear_list(zones, keep)
    return zones
end

function Dodge.clearance(zone, point, hull)
    local x, y = point.x - zone.origin.x, point.y - zone.origin.y
    if zone.circle then return math.sqrt(x * x + y * y) - zone.width - hull, zone.impact, x, y, zone.expires end
    local along = x * zone.fx + y * zone.fy
    local depth = math.max(zone.min_range or 0, math.min(zone.length, along))
    local dx, dy = x - depth * zone.fx, y - depth * zone.fy
    local radius = zone.width + (zone.end_width - zone.width) * depth / zone.length + hull
    local gap = math.sqrt(dx * dx + dy * dy) - radius
    local impact = zone.release_at + zone.delay + (zone.speed > 0 and depth / zone.speed or 0)
    local ends = impact + zone.linger
    if zone.projectile and gap < 0 then
        local side = x * zone.fy - y * zone.fx
        local span = math.sqrt(math.max(0, radius * radius - side * side))
        impact = zone.release_at + math.max(0, along - span) / zone.speed
        ends = zone.release_at + math.min(zone.length, along + span) / zone.speed + zone.linger
    end
    return gap, impact, dx, dy, ends
end

function Dodge.landing(u, point, zones, hull, protected)
    for _, zone in ipairs(zones) do
        if (not zone.targeted or zone.target == u) and (zone.piercing or not protected) then
            local gap, _, _, _, ends = Dodge.clearance(zone, point, hull + 14)
            if gap < 0 and S.now <= ends then return false end
        end
    end
    return GridNav.IsTraversable(point)
        and #(Trees.InRadius(point, 35, true) or {}) == 0
        and #(TempTrees.InRadius(point, 35) or {}) == 0
end

function Dodge.destination(u, slot, here, zones, threat, hull, clearance, dx, dy, budget, protected, blink, avoid, safe_exit)
    local angle
    if math.abs(dx) + math.abs(dy) > 1 then
        angle = math.atan(dy, dx)
    elseif not threat.fx then
        angle = 2 * math.pi * slot / #S.units
    else
        angle = math.atan(threat.fy, threat.fx) + (slot % 2 == 0 and math.pi / 2 or -math.pi / 2)
    end
    local shortest = math.max(blink and 210 or 60, 32 - clearance)
    local step = blink and 95 or 35
    for length = shortest, math.min(blink and 1250 or 840, budget), step do
        for _, delta in ipairs(Dodge.angles) do
            local point =
                Vector(here.x + length * math.cos(angle + delta), here.y + length * math.sin(angle + delta), here.z)
            if
                (not avoid or distance(point, avoid) >= 55)
                and (not safe_exit or (safe(point, 330) and not Rescue.ward_danger(point)))
                and (not blink or (not Rescue.ward_danger(point) and safe(point, threat.range_escape and 480 or 330)))
                and Dodge.landing(u, point, zones, hull, protected)
            then
                return point
            end
        end
    end
end

Dodge.actions = {
    move = "mc_dodge_walk",
    blink = "mc_dodge_blink",
    force = "mc_dodge_force",
    dispel = "mc_dodge_dispel",
    bkb = "mc_dodge_bkb",
    dig = "mc_dodge_dig",
}

function Dodge.note(u, r, threat, impact, action, point)
    local retry = action == "force" and 0.46 or 0.22
    r.dodge = { threat = threat, point = point, issued_at = S.now, retry_at = S.now + retry, action = action }
    r.dodge.aim_revision = threat.aim_revision
    if action == "move" then r.dodge.start = pos(u) end
    if point then r.dodge_respite = S.now + retry + 0.2 end
    r.save_until = math.max(r.save_until, S.now + 0.24, math.min(impact + 0.2, S.now + 1.5))
    if S.blink and S.blink.caster == u then S.blink.interrupted = true end
    if ui.capture:Get() then
        r.capture_event = {
            key = "mc_capture_dodge",
            value = L(Dodge.actions[action]) .. " · " .. threat.label,
            until_at = S.now + 1.8,
        }
    end
    trace_combo_spell("Dodge", threat.name .. ":" .. action, string.format(" meepo=%d", index(u)))
end

function Forecast.estimate_damage(u, threat, here)
    local damage = threat.damage or 0
    if (threat.per_hero or 0) > 0 then
        for _, other in ipairs(S.units) do
            if not absent(other) and distance(pos(other), threat.origin) <= threat.width then
                damage = damage + threat.per_hero
            end
        end
    end
    if threat.physical then
        if threat.attack and state(u, M.MODIFIER_STATE_ATTACK_IMMUNE) then return 0 end
        return damage * NPC.GetArmorDamageMultiplier(u)
    end
    if not threat.pure then damage = damage * NPC.GetMagicalArmorDamageMultiplier(u) end
    return damage
end

function Dodge.risk(u, threat)
    local here, hp = pos(u), Unit.hp_pct(u)
    local damage = Forecast.estimate_damage(u, threat, here)
    local life = Entity.GetHealth(u)
    local pressure = 0
    for _, enemy in ipairs(S.enemies) do
        if distance2(enemy.pos, here) <= 810000 then pressure = pressure + 1 end
    end
    local serious = (threat.disable and (not threat.trap or pressure > 0))
        or damage >= life * 0.25
        or (hp <= 26 and damage > 0)
    local high_risk = damage >= life * 0.72
        or (serious and (hp <= ui.save_dig_hp:Get() + 8 or (threat.disable and pressure >= 2 and hp <= 58)))
    local projected_hp = hp - 100 * damage / math.max(1, Entity.GetMaxHealth(u))
    if not high_risk and threat.circle and threat.disable and pressure >= 2
        and (threat.name == "bex_cosmic_horrors" or threat.name == "bex_howling_mass") then
        local nearby = 0
        for _, enemy in ipairs(S.enemies) do
            if enemy.real and distance2(enemy.pos, here) <= 810000 then
                nearby = nearby + 1
                if nearby >= 2 then
                    high_risk = true
                    break
                end
            end
        end
    end
    if threat.trap then
        local loss = recent_health_loss(u, hp)
        local threshold = ui.save_dig_hp:Get()
        projected_hp = projected_hp - loss * 0.45
        high_risk = damage >= life * 0.72
            or (pressure > 0 and projected_hp <= threshold and (pressure >= 2 or loss >= 12 or hp <= threshold))
    end
    return serious, high_risk, damage, pressure, projected_hp
end

function Dodge.ability_status(u, a, item)
    if not a then return "missing", -1 end
    local cd = Ability.GetCooldown(a) or 0
    if not commandable(u) then return "controlled", cd end
    if state(u, M.MODIFIER_STATE_ROOTED) then return "rooted", cd end
    if cd > 0.05 then return "cooldown", cd end
    if NPC.GetMana(u) < (Ability.GetManaCost(a) or 0) then return "no_mana", cd end
    if item and state(u, M.MODIFIER_STATE_MUTED) then return "muted", cd end
    if not item and NPC.IsSilenced(u) then return "silenced", cd end
    if not castable(u, a, item) then return "unavailable", cd end
    return "ready", cd
end

function Dodge.blink(u)
    if not ui.dodger_blink:Get() then return nil, "disabled", -1 end
    if Unit.is_anchor(u) then return nil, "anchor", -1 end
    local status, cooldown = "missing", -1
    for _, name in ipairs(K.BLINKS) do
        local blink = NPC.GetItem(u, name, true)
        if blink then
            local reason, cd = Dodge.ability_status(u, blink, true)
            if reason == "ready" then return blink, reason, cd end
            if status == "missing" then
                status, cooldown = reason, cd
            end
        end
    end
    return nil, status, cooldown
end

function Dodge.force(u, here, zones, threat, hull, protected, time_left, lead)
    if
        not ui.save_tools:Get("pike")
        or threat.marked == u
        or (not threat.circle and not threat.origin)
        or (threat.targeted and not threat.range_escape)
        or Unit.is_anchor(u)
    then
        return
    end
    local item = enabled_item(u, "item_force_staff", false) or enabled_item(u, "item_hurricane_pike", false)
    if not item then return end
    local distance_to_push = special(item, "push_length")
    local push_time = special(item, "push_time")
    if distance_to_push <= 0 or push_time <= 0 or time_left < push_time + lead then return end
    local f = Entity.GetRotation(u):GetForward()
    local point = Vector(here.x + f.x * distance_to_push, here.y + f.y * distance_to_push, here.z)
    if safe(point, 310) and Dodge.landing(u, point, zones, hull, protected) then return item, point end
end

function Dodge.decision(u, r, threat, info, choice)
    if ui.dx:Get() then DodgeStats.decision(r, threat, info, choice) end
    if not ui.rescue_trace:Get() then return end
    local key = table.concat({
        threat.name or "unknown",
        choice,
        info.walk,
        info.blink,
        info.dig,
        info.order,
        info.overlap,
        tostring(info.critical),
    }, "/")
    r.dodge_journal = r.dodge_journal or {}
    local prior = r.dodge_journal[key]
    r.dodge_journal[key] = S.now
    if prior and S.now - prior <= 0.65 then return end
    local point = info.blink_point and string.format("%.0f,%.0f", info.blink_point.x, info.blink_point.y) or "none"
    Log.Write(
        string.format(
            "[OpenAI Five] Dodge %.2f meepo=#%d spell=%s choice=%s t=%.2fs timing=%s "
                .. "hp=%.0f%% projected_hp=%.0f%% estimated_damage=%.0f enemies=%d critical=%s overlap=%s "
                .. "order=%s walk=%s budget=%.0f blink=%s blink_cd=%.2fs blink_point=%s dig=%s dig_cd=%.2fs dig_needed=%.2fs",
            GameRules.GetDOTATime(false, false),
            r.slot,
            threat.name or "unknown",
            choice,
            info.time_left,
            info.timing,
            Unit.hp_pct(u),
            info.projected_hp,
            info.damage,
            info.pressure,
            tostring(info.critical),
            info.overlap,
            info.order,
            info.walk,
            info.walk_budget,
            info.blink,
            info.blink_cd,
            point,
            info.dig,
            info.dig_cd,
            info.dig_needed
        )
    )
end

function Dodge.check_blink(u, r, here)
    local check = r.dodge_blink_check
    if not check then return end
    local travelled = here and distance(check.origin, here) or 0
    if here then
        local walk_limit = NPC.GetMoveSpeed(u) * (S.now - check.observed_at) + 60
        check.jumped = check.jumped or distance(check.last_pos, here) > walk_limit
        check.last_pos, check.observed_at = here, S.now
    end
    local cd = Entity.IsEntity(check.ability) and (Ability.GetCooldown(check.ability) or 0) or 0
    local arrived = here
        and distance(here, check.point) <= 110
        and travelled >= distance(check.origin, check.point) * 0.65
        and (check.jumped or cd > check.damage_lock + 0.10)
    if not arrived and here and S.now < check.deadline then return end
    if ui.rescue_trace:Get() then
        Log.Write(
            string.format(
                "[OpenAI Five] Dodge %.2f meepo=#%d spell=%s blink_result=%s travelled=%.0f cd=%.2fs",
                GameRules.GetDOTATime(false, false),
                r.slot,
                check.dodge.threat.name or "unknown",
                arrived and "landed" or "unconfirmed",
                travelled,
                cd
            )
        )
    end
    if ui.dx:Get() then DodgeStats.add(r, arrived and "mc_dx_confirm" or "mc_dx_miss", check.dodge.threat.name) end
    r.dodge_blink_check = nil
    if not arrived and r.dodge == check.dodge then
        r.dodge, r.dodge_respite = nil, nil
        if r.until_at <= check.dodge.issued_at + 0.18 then r.until_at = math.min(r.until_at, S.now) end
    end
end

function Dodge.preserve_poof(r, threat, serious, critical, time_left, lead)
    if not (r.combat_poof or r.precast) or critical then return false end
    if threat.warning or (not serious and not threat.disable) then return true end
    local remaining = math.max(0, (r.until_at or S.now) - S.now)
    return time_left > remaining + lead + 0.16
end

function Dodge.walk(u, r, point, threat, impact)
    local prev = r.dodge
    if point and prev and prev.action == "move" and prev.threat == threat and prev.start and prev.point
        and prev.aim_revision == threat.aim_revision and S.now - prev.issued_at < 0.45
        and impact > S.now + 0.16 and not r.combat_poof and not r.precast and NPC.IsRunning(u)
        and distance(prev.point, point) <= 24
        and distance(pos(u), point) + 24 < distance(prev.start, point) then
        r.until_at = math.max(r.until_at, S.now + 0.08)
        return true
    end
    if not point or not issue(u, order.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, point, nil, "mcl_cast_dodge") then
        return false
    end
    r.combat_poof, r.precast, r.last_order, r.until_at = nil, nil, nil, S.now + 0.14
    Dodge.note(u, r, threat, impact, "move", point)
    return true
end

function Dodge.unit(u, r, slot, zones, lead)
    if not r then return end
    if #zones == 0 and not r.has_dodge_shot and not r.dodge_blink_check then
        r.dx_last = nil
        r.dodge_journal = nil
        if r.dodge and S.now >= r.dodge.retry_at then r.dodge = nil end
        return
    end
    local here = alive(u) and pos(u)
    if r.dodge_blink_check then Dodge.check_blink(u, r, here) end
    local manual_pause = S.now < (r.manual_dodge_until or -math.huge)
    if not here or absent(u) or (#zones == 0 and not r.has_dodge_shot) then
        r.dodge_journal = nil
        return
    end
    local hull = NPC.GetHullRadius(u)
    local protected = immune(u)
    local threat, impact, clearance, dx, dy, protect_until, armed_trap
    local shot = Dodge.next_shot(u, r, false)
    if shot and shot.impact_at <= S.now + 0.65 and not protected
        and (not manual_pause or select(2, Dodge.risk(u, shot))) then
        threat, impact = shot, shot.impact_at
    end
    for _, zone in ipairs(zones) do
        if
            (not zone.targeted or zone.target == u)
            and (zone.piercing or not protected)
            and (not zone.targeted or Dodge.risk(u, zone))
        then
            local gap, hit, x, y, ends = Dodge.clearance(zone, here, hull)
            local armed = zone.trap and hit < S.now
            if armed then hit = S.now + 0.14 end
            local urgent = not threat
                or (threat.warning and not zone.warning)
                or ((not threat.warning) == not zone.warning and hit < impact)
            if threat and (threat.walk_only or false) ~= (zone.walk_only or false) then
                urgent = not zone.walk_only
            end
            if gap < 0 and ends >= S.now and urgent
                and (not manual_pause or select(2, Dodge.risk(u, zone))) then
                threat, impact, clearance, dx, dy = zone, hit, gap, x, y
                protect_until = zone.projectile and ends or hit
                armed_trap = armed
            end
        end
    end
    if not threat then
        r.dodge, r.dodge_journal, r.dx_last = nil, nil, nil
        return
    end
    if ui.rescue_trace:Get() then Trace.rescue_threat(u, threat, impact) end
    local last = r.dodge
    local stalled
    if last and last.threat == threat and last.aim_revision == threat.aim_revision and S.now < last.retry_at then
        if not last.start or S.now - last.issued_at < math.max(0.15, lead) or distance(here, last.start) >= 12 then
            return
        end
        stalled = last.point
        if ui.dx:Get() then DodgeStats.add(r, "mc_dx_stuck", threat.name) end
        last.retry_at = S.now
    end
    local time_left = impact - S.now
    local serious, high_risk, damage, pressure, projected_hp = Dodge.risk(u, threat)
    local overlap = "none"
    if threat.trap and not high_risk then
        for _, zone in ipairs(zones) do
            if
                not zone.trap
                and not zone.warning
                and (not zone.targeted or zone.target == u)
                and (zone.piercing or not protected)
            then
                local gap, hit, _, _, ends = Dodge.clearance(zone, here, hull)
                if gap < 0 and ends >= S.now and hit <= S.now + 0.55 then
                    local _, critical = Dodge.risk(u, zone)
                    if critical then
                        serious, high_risk, overlap = true, true, zone.name or "unknown"
                        break
                    end
                end
            end
        end
    end
    local rooted = state(u, M.MODIFIER_STATE_ROOTED)
    local can_leave = threat.marked ~= u and (not threat.targeted or threat.range_escape)
    local own_poof = (r.combat_poof or r.precast) and not manually_controlled(r)
    local can_order = free(u, nil, true)
    local blink, blink_status, blink_cd = Dodge.blink(u)
    if r.dodge_blink_check then
        blink, blink_status = nil, "awaiting_previous_order"
    end
    local dig = ui.save_dig:Get() and NPC.GetAbility(u, K.DIG)
    local dig_status, dig_cd = Dodge.ability_status(u, dig, false)
    if not ui.save_dig:Get() then dig_status = "disabled" end
    local dig_needed = dig_status == "ready" and (Ability.GetCastPoint(dig, true) or 0) + lead or -1
    local walk_status = rooted and "rooted" or (can_leave and clearance and "no_safe_point" or "no_ground_exit")
    local info = {
        time_left = time_left,
        timing = armed_trap and "trap_estimate" or "predicted",
        projected_hp = projected_hp,
        damage = damage,
        pressure = pressure,
        critical = high_risk,
        overlap = overlap,
        order = can_order and "free" or (own_poof and "own_poof" or "blocked"),
        walk = walk_status,
        walk_budget = 0,
        blink = blink and "ready_not_evaluated" or blink_status,
        blink_cd = blink_cd,
        dig = dig_status == "ready" and "ready_not_evaluated" or dig_status,
        dig_cd = dig_cd,
        dig_needed = dig_needed,
    }
    if not commandable(u) or r.carry or NPC.HasModifier(u, "modifier_meepo_fling_held_caster") then
        Dodge.decision(u, r, threat, info, "control_or_carry")
        return
    end
    if not can_order and (not own_poof or threat.walk_only) then
        Dodge.decision(u, r, threat, info, "busy_or_yielding")
        return
    end
    if own_poof and Dodge.preserve_poof(r, threat, serious, high_risk, time_left, lead) then
        Dodge.decision(u, r, threat, info, "keep_poof")
        return
    end
    if S.now < (r.external_until or -math.huge) and ui.synergy:Get() and not high_risk then
        Dodge.decision(u, r, threat, info, "external_order")
        return
    end
    local mass = threat.name == "bex_howling_mass" and threat.circle and time_left <= 0
    local cosmic = threat.name == "bex_cosmic_horrors" and threat.circle
    local remaining = mass and threat.expires - S.now or time_left
    local protection = mass and S.now or protect_until or impact
    if clearance and can_leave and not rooted then
        local speed = NPC.GetMoveSpeed(u)
        local budget = threat.warning and math.max(760, speed * 2.2) or speed * math.max(0, time_left - lead - 0.10)
        if mass and not own_poof and speed > 0 then
            local walk_time = math.max(0, remaining - lead - 0.10)
            budget = speed * (high_risk and math.min(0.20, walk_time) or walk_time)
        end
        info.walk_budget = budget
        if budget < math.max(60, 32 - clearance) then info.walk = "exit_outside_budget" end
        local point =
            Dodge.destination(u, slot, here, zones, threat, hull, clearance, dx, dy, budget, protected, false, stalled)
        if Dodge.walk(u, r, point, threat, protection) then
            info.walk = "within_budget"
            Dodge.decision(u, r, threat, info, "walk")
            return
        end
        if
            threat.ground_aim and not cosmic
            and time_left > lead + 0.05
            and not own_poof
            and (not r.dodge or r.dodge.threat ~= threat or r.dodge.aim_revision ~= threat.aim_revision)
            and (time_left > 0.78 or (not blink and not high_risk))
        then
            local exit = Dodge.destination(
                u,
                slot,
                here,
                zones,
                threat,
                hull,
                clearance,
                dx,
                dy,
                math.max(60, 102 - clearance),
                protected
            )
            if exit and safe(exit, 330) and Dodge.walk(u, r, exit, threat, protection) then
                info.walk = "best_effort"
                Dodge.decision(u, r, threat, info, "cosmic_step")
                return
            end
        end
        if threat.trap and not high_risk and budget < speed * 0.45 then
            local late_point = Dodge.destination(
                u,
                slot,
                here,
                zones,
                threat,
                hull,
                clearance,
                dx,
                dy,
                speed * 0.45,
                protected,
                false,
                stalled
            )
            if Dodge.walk(u, r, late_point, threat, protection) then
                info.walk = "best_effort"
                if dig_status == "ready" then info.dig = "risk_below_threshold" end
                Dodge.decision(u, r, threat, info, "leave_trap")
                return
            end
        end
    end
    if threat.walk_only then
        Dodge.decision(u, r, threat, info, "hold_saves")
        return
    end
    if threat.warning or (time_left < -0.07 and not threat.projectile and (threat.linger or 0) <= 0.16) then
        Dodge.decision(u, r, threat, info, "warning_or_late")
        return
    end
    if threat.name == "void_spirit_astral_step" and not high_risk then serious = false end
    if not serious then
        if blink_status == "ready" then info.blink = "risk_below_threshold" end
        if dig_status == "ready" then info.dig = "risk_below_threshold" end
        Dodge.decision(u, r, threat, info, "hold_saves")
        return
    end
    if
        can_order
        and time_left >= lead
        and ((threat.marked == u and time_left <= 0.48) or (rooted and high_risk and time_left >= 0.32))
        and Rescue.save_actions.disperser.use(u)
    then
        Dodge.note(u, r, threat, protection, "dispel")
        Dodge.decision(u, r, threat, info, "dispel")
        return
    end
    local blink_point, force, force_point
    local mass_save = mass and remaining > lead + 0.20
    if not rooted and (time_left >= lead or mass_save) then
        if can_leave then
            force, force_point = Dodge.force(u, here, zones, threat, hull, protected, remaining, lead)
        end
        if blink and (can_leave and clearance or threat.disjoint) and time_left <= 0.78 then
            if not clearance then
                local away = threat.source and Entity.IsEntity(threat.source) and pos(threat.source) or here
                dx, dy = here.x - away.x, here.y - away.y
            end
            local range = special(blink, "blink_range") - 32
            blink_point =
                Dodge.destination(u, slot, here, zones, threat, hull, clearance or 0, dx, dy, range, protected, true)
            info.blink = blink_point and "safe_point" or "no_safe_point"
            info.blink_point = blink_point
        elseif blink then
            info.blink = time_left > 0.78 and "waiting_window" or "cannot_evade_spell"
        end
    elseif blink then
        info.blink = "too_late"
    end
    local fallback
    if (mass or cosmic) and can_order and not own_poof and not rooted and clearance
        and remaining > lead + 0.05 and not blink_point and not force_point then
        fallback = Dodge.destination(u, slot, here, zones, threat, hull, clearance, dx, dy,
            math.max(60, 137 - clearance), protected, false, stalled, true)
        if not fallback and blink and info.blink == "no_safe_point" and threat.disable then
            high_risk, info.critical = true, true
        end
    end
    local bkb = (not threat.trap or high_risk)
        and (not mass or (mass_save and high_risk))
        and time_left <= 0.42
        and ui.save_bkb:Get()
        and not threat.piercing
        and enabled_item(u, "item_black_king_bar", false)
    local dig_time
    if dig_status == "ready" then
        if not high_risk then
            info.dig = "risk_below_threshold"
        elseif not mass and time_left > (cosmic and math.max(0.48, dig_needed + 0.10) or 0.48) then
            info.dig = "waiting_window"
        elseif remaining + 0.0001 < dig_needed + (mass and 0.20 or 0) then
            info.dig = "too_late"
        else
            dig_time, info.dig = dig_needed, "fits_window"
        end
    end
    local choice = "no_safe_action"
    if
        not can_order
        and own_poof
        and remaining >= lead + 0.05
        and (blink_point or force_point or bkb or (dig_time and dig_time + 0.06 <= remaining))
    then
        if issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_dodge_cancel_poof") then
            r.combat_poof, r.precast, r.last_order, r.until_at = nil, nil, nil, S.now + 0.04
            r.save_until = math.max(r.save_until, S.now + 0.18)
            if S.blink and S.blink.caster == u then S.blink.interrupted = true end
            choice = "cancel_poof"
        end
    elseif force and cast(u, force, order.DOTA_UNIT_ORDER_CAST_TARGET, u, nil, "mcl_dodge_force", true) then
        Dodge.note(u, r, threat, protection, "force", force_point)
        choice = "force_order"
    elseif blink_point and Rescue.save_actions.blink.use(u, blink_point) then
        Dodge.note(u, r, threat, protection, "blink", blink_point)
        r.dodge_blink_check = {
            dodge = r.dodge,
            ability = blink,
            origin = here,
            point = blink_point,
            last_pos = here,
            observed_at = S.now,
            deadline = S.now + lead + 0.14,
            damage_lock = special(blink, "blink_damage_cooldown"),
        }
        choice = "blink_order"
    elseif bkb and Rescue.save_actions.bkb.use(u, threat.name) then
        Dodge.note(u, r, threat, protection, "bkb")
        choice = "bkb_order"
    elseif dig_time and dig_threat(u) and Rescue.save_actions.dig.use(u, true) then
        Dodge.note(u, r, threat, protection, "dig")
        choice = "dig_order"
    elseif fallback and info.dig ~= "waiting_window"
        and (not r.dodge or r.dodge.threat ~= threat or r.dodge.aim_revision ~= threat.aim_revision or stalled)
        and Dodge.walk(u, r, fallback, threat, protection) then
        info.walk = "best_effort"
        choice = mass and "leave_mass" or "cosmic_step"
    elseif time_left <= 0.28 and ui.order_trace:Get() then
        trace_combo_spell(
            "Dodge",
            threat.name .. ":no_safe_action",
            string.format(" meepo=%d t=%.2f rooted=%s", index(u), time_left, tostring(rooted))
        )
    end
    Dodge.decision(u, r, threat, info, choice)
end

function Dodge.run()
    if not ui.dodger:Get() and ui.safe_combo:Get() and ui.combo_key:IsDown() then return Dodge.zones() end
    if not ui.dodger:Get() then
        S.neutral_casters, S.neutral_scan_at = nil, nil
        S.dodge_casts, S.dodge_projectiles, S.dodge_launched, S.dodge_particles = nil, nil, nil, nil
        S.echo_watch = nil
        Utils.clear_list(S.dodge_zones)
        if S.dx_running then
            for _, r in pairs(S.records) do
                r.dx_watch, r.dx_last, r.dodge, r.dodge_blink_check, r.dodge_journal = nil, nil, nil, nil, nil
            end
            S.dx_running = nil
        end
        return
    end
    S.dx_running = true
    local zones = Dodge.zones()
    local lead, main_margin, clone_margin
    for slot, u in ipairs(S.units) do
        local r = record(u)
        if r and r.dx_watch then DodgeStats.check_exit(u, r, zones) end
        if r and (#zones > 0 or r.has_dodge_shot or r.dodge_blink_check or r.dodge or r.dodge_journal) then
            if not lead then
                local latency = NetChannel and NetChannel.GetLatency and NetChannel.GetLatency()
                lead = math.min(0.20, (latency or 0) + 0.04)
                main_margin, clone_margin = ui.dx_main:Get() * 0.001, ui.dx_clones:Get() * 0.001
            end
            Dodge.unit(u, r, slot, zones, lead + (u == S.main and main_margin or clone_margin))
        end
    end
    return zones
end

function Trace.audit_dig(u, r, hp, dig, committed, escaping, selected)
    if not ui.save_dig:Get() or not (dig or r.wg_confirmed or hp <= ui.save_dig_hp:Get()) then
        r.wg_dig_hold = nil
        return
    end
    local ability = dig or NPC.GetAbility(u, K.DIG)
    local reason, cd = Dodge.ability_status(u, ability, false)
    if NPC.HasModifier(u, K.MOD_DUEL) then
        reason = "duel"
    elseif not ability or Ability.IsHidden(ability) or Ability.GetLevel(ability) < 1 then
        reason = "missing"
    elseif reason == "ready" then
        if committed then
            reason = "rescue_lock"
        elseif escaping then
            reason = "dodging"
        elseif not dig then
            reason = "threshold"
        elseif not selected then
            reason = "no_threat"
        elseif busy(u) then
            reason = "casting"
        elseif r.until_at > S.now then
            reason = "order_lock"
        elseif yielding(u, true) then
            reason = "yielding"
        end
    end
    if r.wg_dig_hold == reason then return end
    r.wg_dig_hold = reason
    Windguild.event(r, "dig_state", string.format("state=%s hp=%.0f cd=%.2f", reason, Entity.GetHealth(u), cd))
end

function Rescue.retreat_point(u, here, enemy)
    if not free(u, nil, true) or state(u, M.MODIFIER_STATE_ROOTED) then return end
    local home = S.fountain
    local threat = pos(enemy)
    local base = math.atan(here.y - threat.y, here.x - threat.x)
    local best, score
    local hull = NPC.GetHullRadius(u)
    local home_dist = home and distance(here, home)
    local fountain_limit = math.min(2100, distance(here, S.enemy_fountain))
    for i = 0, 15 do
        local angle = base + i * math.pi / 8
        local dx, dy = 500 * math.cos(angle), 500 * math.sin(angle)
        local point = Vector(here.x + dx, here.y + dy, here.z)
        if Dodge.landing(u, point, S.dodge_zones, hull, false)
            and not Rescue.ward_danger(point) and distance(point, S.enemy_fountain) >= fountain_limit then
            local nearest, penalty = 1500, 0
            for _, e in ipairs(S.enemies) do
                if targetable(e.u) and distance(here, e.pos) <= 1700 then
                    nearest = math.min(nearest, distance(point, e.pos))
                    local gap = math.sqrt(Farm.segment_distance_sq(e.pos, here, dx, dy, 250000))
                    penalty = penalty + math.max(0, math.min(450, distance(here, e.pos)) - gap) * 3
                end
            end
            for _, tower in ipairs(S.enemy_towers) do
                local gap = math.sqrt(Farm.segment_distance_sq(tower, here, dx, dy, 250000))
                penalty = penalty + math.max(0, math.min(975, distance(here, tower)) - gap) * 5
            end
            local value = nearest - penalty + (home and (home_dist - distance(point, home)) * 0.35 or 0)
            if (not score or value > score) and GridNav.IsTraversableFromTo(here, point) then
                best, score = point, value
            end
        end
    end
    return best
end
function Rescue.rejoin_after_dig(u, r, hp)
    if not r.dig_rejoin then return end
    if not r.recover_hold or manually_controlled(r)
        or r.carry or r.escape_cast or r.save_landing then
        r.dig_rejoin = nil
        return
    end
    if not S.combo_held or not ui.smart:Get() or not ui.safe_combo:Get()
        or r.recover_hp or hp < math.max(70, ui.save_dig_hp:Get() + 12)
        or (r.incoming_until or -math.huge) > S.now or r.shard_guard == S.now
        or (r.manual or -math.huge) > S.now or (r.external_until or -math.huge) > S.now
        or r.save_until > S.now or (r.hurt and S.now - r.hurt < 0.65)
        or not targetable(S.target) or distance(pos(u), pos(S.target)) > 550
        or not free(u, nil, true) or Rescue.dig_busy(u, r) or r.burst_eta
        or (r.forecast and (r.forecast.loss > 0 or r.forecast.soon > 0 or r.forecast.control <= 0.65))
        or Rescue.hex_threat(u, true) or not Rescue.safe_arrival(u, pos(u), 0)
        or Combat.exposed(pos(u)) or Combat.exposed(pos(S.target))
        or not Rescue.safe_arrival(u, pos(S.target), 0, true) then return end
    r.recover_hold, r.dig_rejoin = nil, nil
    if ui.rescue_trace:Get() then Trace.rescue_change(u, "dig_rejoin", S.now, "hp=" .. math.floor(hp)) end
end
function Rescue.team()
    local injured = {}
    local limit = math.max(ui.save_shard_hp:Get(), ui.save_poof_hp:Get(), ui.save_dig_hp:Get())
    local escape_thr = ui.save_poof_hp:Get()
    local tracing = ui.rescue_trace:Get()
    local combo = tracing and ui.combo_key:IsDown()
    for _, u in ipairs(S.units) do
        local r = record(u)
        if r and Unit.teleporting(u) then
            if tracing then Trace.rescue_change(u, "tp_guard", "active", "orders=held") end
        elseif r and not absent(u) and not r.carry then
            if r.poof_watch and not r.escape_cast then
                local a = NPC.GetAbility(u, K.POOF)
                if S.now > r.poof_watch or not a or Ability.GetCooldown(a) > 0 then
                    r.poof_watch = nil
                elseif NPC.IsSilenced(u) and not manually_controlled(r) then
                    r.silence_retry, r.poof_watch = S.now + 1.25, nil
                end
            end
            if r.save_landing then
                if r.manual > S.now then
                    r.save_landing = nil
                elseif free(u) and issue(u, order.DOTA_UNIT_ORDER_HOLD_POSITION, nil, nil, nil, "mcl_save_landed") then
                    r.until_at, r.save_landing = S.now + 0.12, nil
                end
            end
            local hp = Unit.hp_pct(u)
            local carrier = r.post_shard and Rescue.after_shard(u, r)
            if carrier then
                r.save_until = math.max(r.save_until, S.now + 0.18)
                if tracing then Trace.rescue_change(u, "post_shard", tostring(index(carrier)), "enemy=" .. index(carrier)) end
            end
            local early_anchor = early_escape_destination(u, hp)
            local dig = Rescue.emergency_dig(u, hp)
            local control = cc_rescue(u)
            if NPC.HasModifier(u, "modifier_puck_coiled") and NPC.IsRunning(u) then Combat.stop_chase(u, true) end
            local interrupted = r.silence_retry and S.now <= r.silence_retry and NPC.IsSilenced(u)
                and enemy_at(pos(u), 1200, true)
            local rate = recent_health_loss(u, hp)
            local f = r.forecast
            local projected_hp = hp - math.max(rate * 0.32, f and f.soon or 0)
            local escaping = r.dodge
                and r.dodge.point
                and S.now < r.dodge.retry_at
                and projected_hp > 16
                and not state(u, M.MODIFIER_STATE_ROOTED)
            local committed = ui.smart:Get()
                and (
                    S.now < (r.rescue_lock or -math.huge)
                    or (r.dodge and r.dodge.action ~= "move" and S.now < r.dodge.retry_at)
                )
            local retry = ui.save_shard:Get() and Rescue.shard_retry(r)
            local selected = (retry or not committed) and not r.escape_cast and not Rescue.dig_busy(u, r)
                and not not (
                    retry or control
                    or (
                        not escaping
                        and (
                            interrupted or carrier or early_anchor
                            or ((dig or hp <= limit or needs_dispel(u, hp, escape_thr)) and threatened(u))
                        )
                    )
                )
            if S.wg_audit then Trace.audit_dig(u, r, hp, dig, committed, escaping, selected) end
            if tracing then Trace.rescue_sample(u, r, hp, rate, combo, selected, early_anchor, dig, escaping) end
            if selected then
                injured[#injured + 1] = {
                    unit = u,
                    early_anchor = early_anchor,
                    carrier = carrier,
                    dig = dig,
                    urgency = hp
                        - math.max(rate * 0.38, f and f.soon or 0, Windguild.urgent(r) and hp or 0)
                        - (retry and 24 or 0) - (control and 8 or 0) - (r.burst_eta and r.burst_eta <= 0.65 and 30 or 0),
                }
            end
        end
    end
    if #injured > 1 then table.sort(injured, function(a, b) return a.urgency < b.urgency end) end
    local saved_this_tick = 0
    local one_per_tick = ui.save_one and ui.save_one:Get()
    for i, injury in ipairs(injured) do
        if one_per_tick and saved_this_tick >= 1 then
            for j = i, #injured do
                local waiting = record(injured[j].unit)
                if waiting then waiting.save_until = math.max(waiting.save_until, S.next_tick) end
            end
            break
        end
        local u = injury.unit
        local r = record(u)
        if r and not r.carry then
            S.last_emergency = nil
            if save_one(u, injury.early_anchor, injury.dig, injury.carrier) then
                saved_this_tick = saved_this_tick + 1
                r.save_until = math.max(r.save_until, r.until_at, S.now + 0.55)
                if ui.smart:Get() then
                    r.rescue_lock = S.now + 0.16
                    local action = S.last_emergency
                    if ui.dx:Get() and action then
                        DodgeStats.add(
                            r,
                            "mc_smart_order",
                            action.tag:gsub("^mcl_", ""),
                            string.format("hp=%.0f%% caster=%d", Unit.hp_pct(u), index(action.unit))
                        )
                    end
                end
                if ui.order_trace:Get() then
                    local action = S.last_emergency
                    trace_combo_spell(
                        "Save",
                        action and action.tag or "order_sent",
                        string.format(
                            " meepo=%d hp=%.0f%% caster=%d",
                            index(u),
                            Unit.hp_pct(u),
                            action and index(action.unit) or index(u)
                        )
                    )
                end
            elseif
                not manually_controlled(r)
                and (r.dispel_until or -math.huge) <= S.now
                and (injury.carrier or ((Rescue.can_save_poof(u) or ui.save_tp:Get())
                    and Unit.hp_pct(u) <= escape_thr and threatened(u)))
            then
                local here = pos(u)
                local enemy = injury.carrier or enemy_at(here, 1200)
                local destination = S.fountain
                if injury.carrier and r.post_move and r.post_move > S.now and Unit.hp_pct(u) > escape_thr then
                    destination = nil
                elseif enemy then
                    destination = Rescue.retreat_point(u, here, enemy)
                elseif distance(here, destination) <= 750 then
                    destination = nil
                end
                if destination and move(u, destination, "mcl_save_retreat") then
                    saved_this_tick = saved_this_tick + 1
                    r.save_until = math.max(r.save_until, S.now + 0.45)
                    if injury.carrier and Unit.hp_pct(u) > escape_thr then
                        r.post_move = S.now + 0.25
                    else
                        hold_for_recovery(u, escape_thr)
                    end
                    if ui.order_trace:Get() then
                        trace_combo_spell("Save", "retreat", string.format(" meepo=%d hp=%.0f%%", index(u), Unit.hp_pct(u)))
                    end
                else
                    r.save_until = math.max(r.save_until, S.next_tick)
                end
            elseif injury.early_anchor then
                r.save_until = math.max(r.save_until, S.now + 0.25)
            end
        end
    end
    if not ui.save_dodge:Get() then return end
    local cluster
    if ui.smart:Get() and (not S.spread_next or S.now >= S.spread_next or S.spread_next > S.now + 2.5) and #S.units >= 3 then
        for _, u in ipairs(S.units) do
            if not absent(u) and NPC.HasModifier(u, "modifier_life_stealer_infest_enemy_hero") then
                cluster = nil
                break
            end
            if not cluster and not absent(u) and enemy_at(pos(u), 1000, true) then
                local near, hurt = 0, 0
                for _, v in ipairs(S.units) do
                    local r = record(v)
                    if r and not absent(v) and distance(pos(u), pos(v)) <= 300 then
                        near = near + 1
                        if r.hurt and S.now - r.hurt < 0.55 and (r.hp_loss_rate or 0) >= 8 then hurt = hurt + 1 end
                    end
                end
                if near >= 3 and hurt >= 2 then cluster = u end
            end
        end
    end
    local function spread_point(p, source_pos, slot, count, separation, u, radius)
        local base = separation >= 1 and math.atan(p.y - source_pos.y, p.x - source_pos.x) or 2 * math.pi * slot / count
        for _, length in ipairs(radius > 600 and { 740, 600, 420 } or { 560, 400 }) do
            for _, delta in ipairs({ 0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5 }) do
                local angle = base + delta
                local point = Vector(p.x + length * math.cos(angle), p.y + length * math.sin(angle), p.z)
                if
                    distance(point, source_pos) >= radius
                    and not Combat.exposed(point) and not Rescue.ward_danger(point)
                    and Rescue.safe_arrival(u, point, length / math.max(1, NPC.GetMoveSpeed(u)), true)
                    and GridNav.IsTraversable(point)
                    and #(Trees.InRadius(point, 60, true) or {}) == 0
                    and #(TempTrees.InRadius(point, 60) or {}) == 0
                then
                    return point
                end
            end
        end
    end
    for _, source in ipairs(S.units) do
        if not absent(source) then
            local infest = NPC.HasModifier(source, "modifier_life_stealer_infest_enemy_hero")
            local marked = infest or source == cluster
            for _, mod in ipairs(K.MOD_SPREAD) do
                if
                    (mod ~= "modifier_dark_willow_cursed_crown" or not ui.dodger:Get())
                    and NPC.HasModifier(source, mod)
                then
                    marked = true
                    break
                end
            end
            if marked then
                local source_pos = pos(source)
                for slot, u in ipairs(S.units) do
                    local r = record(u)
                    if
                        r
                        and u ~= source and u ~= S.combo_cover and not manually_controlled(r)
                        and r.shard_guard ~= S.now and (r.incoming_until or -math.huge) <= S.now
                        and not r.carry and not r.escape_cast and not r.combat_poof and not r.precast
                        and not Unit.teleporting(u) and (r.manual or 0) <= S.now
                        and not Unit.is_anchor(u)
                        and S.now >= (r.manual_dodge_until or -math.huge)
                        and r.save_until <= S.now and not r.save_landing
                        and not (r.dodge and S.now < r.dodge.retry_at)
                        and free(u)
                    then
                        local p = pos(u)
                        local separation = distance(p, source_pos)
                        if separation < (infest and 680 or source == cluster and 310 or 520) then
                            local running_away = false
                            if S.sel[index(u)] and NPC.IsRunning(u) and separation > 1 then
                                local forward = Entity.GetRotation(u):GetForward()
                                local away = forward.x * (p.x - source_pos.x) + forward.y * (p.y - source_pos.y)
                                running_away = away / separation > 0.5
                            end
                            if
                                running_away
                                or move(u, spread_point(p, source_pos, slot, #S.units, separation, u, infest and 680 or 520), "mcl_spread")
                            then
                                if source == cluster then S.spread_next = S.now + 2.5 end
                                r.save_until = math.max(r.save_until, S.now + 0.55)
                            end
                        end
                    end
                end
            end
        end
    end
end

do
    local function avoid_mail(u, target)
        return ui.combo_bm:Get()
            and Unit.hp_pct(u) <= math.max(ui.save_poof_hp:Get(), 35)
            and NPC.HasModifier(target, K.MOD_BM)
    end
    local function participants(point)
        local list = {}
        for _, u in ipairs(S.units) do
            local r = record(u)
            if r and r.dig_rejoin and not absent(u) and not Unit.is_anchor(u) and not Unit.teleporting(u)
                and combo_scope(u, point) then
                Rescue.rejoin_after_dig(u, r, Unit.hp_pct(u))
            end
            if
                r
                and alive(u)
                and not Unit.is_anchor(u)
                and r.shard_guard ~= S.now
                and (r.incoming_until or -math.huge) <= S.now
                and not r.escape_cast and not Unit.teleporting(u)
                and not Unit.is_saving(u, S.now)
                and not r.carry
                and not manually_controlled(r)
                and combo_scope(u, point)
                and (not r.join_after or S.now >= r.join_after or not ui.safe_combo:Get())
                and not Orders.leave_spawn(u, r)
                and not absent(u)
            then
                list[#list + 1] = u
            end
        end
        return list
    end
    local function in_group(units, u)
        for _, other in ipairs(units) do
            if other == u then return true end
        end
        return false
    end
    local function escaping(target, point, units)
        if not NPC.IsRunning(target) then return false end
        local nearest = find_nearest(point, units)
        if not nearest then return false end
        local from = pos(nearest)
        local forward = Entity.GetRotation(target):GetForward()
        return (point.x - from.x) * forward.x + (point.y - from.y) * forward.y > 0
    end
    function Combat.under_cursor()
        local x, y = Input.GetCursorPos()
        if not x or not y then return nil end
        local best, score = nil, ui.combo_fov:Get() ^ 2
        local illusion, illusion_score = nil, score
        for _, e in ipairs(S.enemies) do
            if targetable(e.u) then
                local here = pos(e.u)
                local feet, shown = Render.WorldToScreen(here)
                local top, visible = Render.WorldToScreen(here + Vector(0, 0, (NPC.GetHealthBarOffset(e.u) or 0) + 8))
                if shown and visible then
                    local dx, dy = top.x - feet.x, top.y - feet.y
                    local t = math.max(
                        0,
                        math.min(1, ((x - feet.x) * dx + (y - feet.y) * dy) / math.max(1, dx * dx + dy * dy))
                    )
                    local d = (feet.x + t * dx - x) ^ 2 + (feet.y + t * dy - y) ^ 2
                    if ui.safe_combo:Get() and NPC.IsIllusion(e.u) then
                        if d <= illusion_score then illusion, illusion_score = e.u, d end
                    elseif d <= score then
                        best, score = e.u, d
                    end
                end
            end
        end
        return best or illusion
    end
    local function enemies_near(point, radius)
        local seen, count = {}, 0
        for _, e in ipairs(S.enemies) do
            if (not ui.safe_combo:Get() or e.real) and alive(e.u) and distance(e.pos, point) <= radius then
                local id = index(e.u)
                if not seen[id] then
                    seen[id], count = true, count + 1
                end
            end
        end
        for id, e in pairs(S.memory) do
            if (not ui.safe_combo:Get() or e.real) and not seen[id] and S.now - e.at <= 2.5 and alive(e.u) and distance(e.pos, point) <= radius then
                seen[id], count = true, count + 1
            end
        end
        return count
    end
    function Combat.note_ward(u)
        if not S.main or not Entity.IsEntity(u) or not Entity.IsNPC(u)
            or Entity.GetTeamNum(u) == Entity.GetTeamNum(S.main)
            or NPC.GetUnitName(u) ~= "npc_dota_witch_doctor_death_ward" then return end
        S.wards = S.wards or {}
        S.wards[index(u)] = u
    end

    function Combat.refresh_wards()
        if S.now >= (S.ward_scan or -math.huge) then
            S.ward_scan = S.now + 1.5
            for _, u in ipairs(NPCs.GetAll() or EMPTY) do
                if NPC.GetUnitName(u) == "npc_dota_witch_doctor_death_ward" then Combat.note_ward(u) end
            end
        end
        for id, u in pairs(S.wards or EMPTY) do
            if not alive(u) then S.wards[id] = nil end
        end
    end

    function Combat.exposed(point)
        if not point then return true end
        if S.chrono_positions and ui.safe_combo:Get() then
            for _, frozen in ipairs(S.chrono_positions) do
                if distance2(point, frozen) <= 160000 then return true end
            end
        end
        if ui.safe_chase:Get() then
            if distance2(point, S.enemy_fountain) < 4410000 then return true end
            for _, tower in ipairs(S.enemy_towers) do
                if distance2(point, tower) < 810000 then return true end
            end
        end
        return ui.safe_combo:Get() and Rescue.ward_danger(point)
    end

    function Combat.stop_chase(u, guarding)
        local r = record(u)
        if not r or manually_controlled(r) or r.combat_poof or r.precast or r.escape_cast
            or r.carry or Unit.is_saving(u, S.now) then return end
        local tag = r.last_order
        if tag == "mcl_attack" or tag == "mcl_combo_approach" or tag == "mcl_search"
            or tag == "mcl_bodyblock" or tag == "mcl_fling_approach" or tag == "mcl_hit_run" then
            if not free(u) then return end
            if issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_stop_chase") then
                r.last_order, r.last_target = nil, nil
                if not guarding then r.until_at = S.now + 0.08 end
            end
        end
    end

    function Combat.cover_ready(u, cover)
        cover = cover or S.combo_cover
        if not cover or cover == u or absent(cover) then return false end
        if not Rescue.stable_destination(cover) or Unit.hp_pct(cover) < 40 then return false end
        local landing = Rescue.poof_landing(u, cover)
        return landing and distance(pos(u), landing) >= 400 and safe(landing, 900)
            and not Farm.gank_near(landing) and not Combat.exposed(landing)
            and Rescue.safe_arrival(u, landing, poof_time(NPC.GetAbility(u, K.POOF)), true)
    end
    function Combat.can_join(u, point, duration, uses_poof)
        if Combat.exposed(point) then return false end
        if not ui.safe_combo:Get() then return Rescue.safe_arrival(u, point, duration) end
        if not Rescue.safe_arrival(u, point, duration, true) then return false end
        local hp = Unit.hp_pct(u)
        local danger = S.combo_crowd or 0
        local limit = ui.save_poof_hp:Get()
        if danger >= 3 then limit = limit + 15 end
        if hp <= math.min(85, limit + 10) then
            local escape = not uses_poof and Rescue.can_save_poof(u) and Unit.can_cast(u, NPC.GetAbility(u, K.POOF))
                and (Rescue.escape_anchor(u) or Combat.cover_ready(u))
            if not escape then limit = limit + 10 end
        end
        local r = record(u)
        local f = r and r.forecast
        return hp > math.min(85, limit)
            and danger <= ui.preblink_max:Get()
            and (not f or not f.control or f.control > duration + 0.08)
    end

    function Combat.reserve_clone(units, point)
        if not ui.safe_combo:Get() or #units < 3 or (S.anchor and Rescue.home_anchor(units[1])) or not ui.combo_spells:Get("poof") then return end
        local best, score
        for _, u in ipairs(units) do
            local r = record(u)
            local d = distance(pos(u), point)
            if u ~= S.main and d > 480 and not r.precast and not r.combat_poof
                and not (S.fling_pair and (u == S.fling_pair.carrier or u == S.fling_pair.ally))
                and not (S.blink and S.blink.caster == u) and not Combat.exposed(pos(u))
                and not enemy_at(pos(u), 450) and Unit.hp_pct(u) >= 40 then
                local net = NPC.GetAbility(u, K.NET)
                local ready = ui.combo_spells:Get("net") and free(u) and castable(u, net) and Ability.GetLevel(net) > 0 and d <= reach(u, net)
                local escape = false
                local field = Rescue.field_ready(S.main, u)
                if not ready or field then
                    for _, other in ipairs(units) do
                        if other ~= u and Rescue.can_save_poof(other) and Unit.can_cast(other, NPC.GetAbility(other, K.POOF))
                            and Combat.cover_ready(other, u) then
                            escape = true
                            break
                        end
                    end
                end
                if ready or escape then
                    local value = (field and escape and 16000 or 0) + (ready and 8000 or 0) + (u == S.combo_cover and 5000 or 0) + math.min(d, 2200)
                    if not score or value > score then best, score = u, value end
                end
            end
        end
        return best
    end
    function script.OnUnitAnimation(d)
        if not d or not S.main or not d.unit or not d.activity then return end
        local activity = d.activity
        if activity ~= Enum.GameActivity.ACT_DOTA_ATTACK and activity ~= Enum.GameActivity.ACT_DOTA_ATTACK2 then return end
        local r = record(d.unit)
        if not r then return end
        local now = GameRules.GetGameTime()
        local windup = d.castpoint and d.castpoint > 0 and d.castpoint or NPC.GetAttackAnimPoint(d.unit) or 0.4
        r.swing_at, r.swing_hit, r.swing_target = now, now + windup, r.last_target
    end

    function Combat.attack_soon(u, target)
        local r = record(u)
        if not r then return false end
        if r.swing_hit and r.swing_hit > S.now and NPC.IsAttacking(u) then
            local delay = r.swing_hit - S.now
            return r.swing_target == target and delay <= 0.45, delay
        end
        local interval = NPC.GetSecondsPerAttack(u, false)
        local windup = NPC.GetAttackAnimPoint(u) or 0.4
        local wait = math.max(0, (r.swing_at or -math.huge) + interval - S.now)
        local turn = NPC.GetTimeToFace(u, target) or 0
        local delay = math.max(wait, turn) + windup
        return delay <= 0.45, delay
    end

    function Combat.attacks_finish(units, target)
        if not ui.safe_combo:Get() or state(target, M.MODIFIER_STATE_ATTACK_IMMUNE) then return false end
        local health = Entity.GetHealth(target)
        local total, latest = 0, 0
        local regen = math.max(0, NPC.GetHealthRegen(target) or 0)
        local armor = NPC.GetArmorDamageMultiplier(target)
        for _, u in ipairs(units) do
            local r = record(u)
            if r and u ~= S.combo_cover and not r.combat_poof and not r.escape_cast
                and free(u) and not state(u, M.MODIFIER_STATE_DISARMED)
                and distance(pos(u), pos(target)) <= NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(target)
                and Combat.supported(units, u, pos(target)) then
                local soon, delay = Combat.attack_soon(u, target)
                if soon then
                    latest = math.max(latest, delay)
                    total = total + math.max(0, NPC.GetTrueDamage(u)) * armor
                    if total >= (health + regen * latest) * 1.12 then return true end
                end
            end
        end
        return false
    end
    local function blink_landed(plan)
        if not plan.from or not plan.to or not alive(plan.caster) then return false end
        local here = pos(plan.caster)
        local range = distance(plan.from, plan.to)
        local moved = distance(here, plan.from)
        local remaining = distance(here, plan.to)
        if range < 150 or moved < range * 0.65 or remaining > math.min(200, range * 0.35) then return false end
        return moved >= 200
            or (plan.item and Entity.IsEntity(plan.item) and (Ability.GetCooldown(plan.item) or 0) > 3.5)
    end
    function Combat.recalc_blink_plan(plan)
        local impact = math.huge
        for _, entry in ipairs(plan.poofs) do
            if entry.impact then impact = math.min(impact, entry.impact) end
        end
        if impact < math.huge and impact ~= plan.impact then
            plan.impact = impact
            plan.jump_at = math.max(plan.jump_at, impact - plan.lead)
        end
    end
    local function detach_prepoof(plan, idx, stop_order)
        local entry = plan.poofs[idx]
        table.remove(plan.poofs, idx)
        if not entry then return end
        local u, a = entry.u, entry.a
        local r = alive(u) and record(u)
        if r and r.precast == plan then
            local active = Entity.IsEntity(a)
                and (
                    Ability.IsInAbilityPhase(a)
                    or Ability.IsChannelling(a)
                    or (not entry.started and S.now < entry.start_by)
                )
            if active and stop_order and not manually_controlled(r) and not r.escape_cast
                and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_abort_prepoof") then
                r.until_at = S.now + 0.12
            elseif not active and r.until_at == entry.held_until then
                r.until_at = math.min(r.until_at, S.now + 0.04)
            end
            r.precast = nil
        end
    end
    local function track_poof(r, a, target, dest, started)
        local turn = r.unit and dest ~= r.unit and alive(dest) and math.min(0.45, NPC.GetTimeToFace(r.unit, dest) or 0) or 0
        local grace = 0.22 + turn + math.min(0.30, NetChannel.GetAvgLatency() or 0)
        r.combat_poof = {
            confirm_by = not started and math.min(r.until_at, S.now + grace) or nil,
            ability = a,
            target = target,
            dest = dest,
            started = started,
            held_until = r.until_at,
            expires = r.until_at + 0.35,
        }
    end
    local function clear_blink(plan)
        S.blink = nil
        for _, entry in ipairs(plan.poofs) do
            local r = record(entry.u)
            if r and r.precast == plan then
                r.precast = nil
                track_poof(r, entry.a, plan.target, plan.caster, entry.started)
            end
        end
    end
    function Combat.cancel_blink(reason, value)
        local plan = S.blink
        if not plan then return end
        if blink_landed(plan) then
            clear_blink(plan)
            return
        end
        S.blink = nil
        if reason then report_block(plan.caster, reason, value) end
        S.blink_retry = S.now + 0.35
        for i = #plan.poofs, 1, -1 do
            detach_prepoof(plan, i, true)
        end
    end
    local function has_prepoof(plan, units)
        local active, changed = false, false
        for i = #plan.poofs, 1, -1 do
            local entry = plan.poofs[i]
            local r = alive(entry.u) and record(entry.u)
            if not r or r.precast ~= plan or not Entity.IsEntity(entry.a) then
                detach_prepoof(plan, i, false)
                changed = true
            else
                local phase = Ability.IsInAbilityPhase(entry.a) or Ability.IsChannelling(entry.a)
                if phase then entry.started = true end
                if not in_group(units, entry.u) or not commandable(entry.u) then
                    detach_prepoof(
                        plan,
                        i,
                        not plan.sent and not Unit.is_saving(entry.u, S.now) and not manually_controlled(r)
                    )
                    changed = true
                elseif phase or (not entry.started and S.now < entry.start_by) then
                    active = true
                else
                    detach_prepoof(plan, i, false)
                    changed = true
                end
            end
        end
        if changed then Combat.recalc_blink_plan(plan) end
        return active and #plan.poofs > 0
    end
    function Combat.rescue_overrides_blink(plan)
        local cancel = plan.interrupted or needs_rescue(plan.caster)
        local changed = false
        for i = #plan.poofs, 1, -1 do
            if needs_rescue(plan.poofs[i].u) then
                local entry = plan.poofs[i]
                local r = record(entry.u)
                if r and r.precast == plan and Entity.IsEntity(entry.a) and not manually_controlled(r)
                    and not r.escape_cast and not Unit.teleporting(entry.u) then
                    table.remove(plan.poofs, i)
                    r.precast = nil
                    track_poof(r, entry.a, plan.target, plan.caster, entry.started)
                    local cast = r.combat_poof
                    cast.abort_prepoof = true
                    if not entry.started then
                        cast.confirm_by = entry.start_by
                        if not plan.sent then cast.pending_stop = entry.start_by end
                    end
                else
                    detach_prepoof(plan, i, false)
                end
                changed = true
            end
        end
        if changed then Combat.recalc_blink_plan(plan) end
        return cancel or #plan.poofs == 0
    end
    local function jump_delay(caster, point)
        return math.min(0.45, NPC.GetTimeToFacePosition(caster, point) or 0)
            + math.min(0.25, NetChannel.GetAvgLatency() or 0)
    end
    function Combat.entry_wait(target, point)
        if not ui.safe_combo:Get() or not ui.combo_spells:Get("net") then return false end
        local net = S.entry_net
        if not net or net.target ~= target or net.hit or S.now > net.arrival + 1.0 then return false end
        if enemies_near(point, 850) < 2 or control(target) > 0.35 then return false end
        return true
    end
    function Combat.send_blink(caster, blink, point)
        if S.now < S.blink_retry then return false end
        if not cast(caster, blink, order.DOTA_UNIT_ORDER_CAST_POSITION, nil, point, "mcl_blink", true) then return false end
        S.blink_retry = S.now + 0.32 + math.min(0.25, NetChannel.GetAvgLatency() or 0)
        return true
    end
    local function blink_step(units, target)
        local plan = S.blink
        local caster, blink, closest
        local point = pos(target)
        for _, u in ipairs(units) do
            if plan then
                if u == plan.caster then
                    caster, blink = u, Unit.get_blink(u, false)
                    break
                end
            elseif u ~= S.combo_cover and free(u) and not state(u, M.MODIFIER_STATE_ROOTED) then
                local a = Unit.get_blink(u, false)
                local d = distance(pos(u), point)
                if
                    a
                    and d >= 360
                    and d <= reach(u, a)
                    and not avoid_mail(u, target)
                    and not needs_rescue(u)
                    and not (NPC.HasModifier(target, K.MOD_BM) and Unit.hp_pct(u) < 50)
                    and (not closest or d < closest)
                then
                    caster, blink, closest = u, a, d
                end
            end
        end
        if plan and plan.sent then
            if blink_landed(plan) then
                clear_blink(plan)
            elseif S.now >= plan.confirm_until then
                Combat.cancel_blink("mc_reason_blink_missed")
            end
            return true
        end
        if Combat.entry_wait(target, point) then
            if plan then Combat.cancel_blink() end
            return false
        end
        if Combat.exposed(point) or (caster and not Combat.can_join(caster, point, jump_delay(caster, point))) then
            if plan then Combat.cancel_blink() end
            return false
        end
        local max_enemies = ui.preblink_max:Get()
        if plan then
            if not ui.preblink:Get() or not ui.combo_spells:Get("poof") then
                Combat.cancel_blink()
                return false
            end
            if target ~= plan.target then
                Combat.cancel_blink("mc_reason_blink_target")
                return false
            end
            if max_enemies < 5 then
                local crowd = enemies_near(point, 850)
                if crowd > max_enemies then
                    Combat.cancel_blink("mc_reason_blink_crowd", crowd)
                    return false
                end
            end
            if
                not blink
                or not free(caster)
                or state(caster, M.MODIFIER_STATE_ROOTED)
                or not has_prepoof(plan, units)
            then
                local cooling = caster and Entity.IsEntity(plan.item) and Ability.GetCooldown(plan.item) > 0
                Combat.cancel_blink(cooling and "mc_reason_blink_cd" or nil)
                return false
            end
            if distance(pos(caster), point) > reach(caster, blink) then
                Combat.cancel_blink("mc_reason_blink_range")
                return false
            end
            if ui.safe_combo:Get() then
                for _, entry in ipairs(plan.poofs) do
                    if not Combat.can_join(entry.u, point, math.max(0, plan.impact - S.now), true) then
                        Combat.cancel_blink()
                        return false
                    end
                end
            end
            if S.now < plan.jump_at then return true end
            if distance(pos(caster), point) < 200 then
                clear_blink(plan)
                return false
            end
            if S.now >= plan.impact - 0.09 then
                Combat.cancel_blink("mc_reason_blink_missed")
                return false
            end
            if not Rescue.safe_arrival(caster, point, jump_delay(caster, point)) then
                Combat.cancel_blink()
                return false
            end
            local origin = pos(caster)
            if Combat.send_blink(caster, blink, point) then
                plan.from, plan.to = origin, point
                plan.sent, plan.confirm_until = true, math.min(plan.impact - 0.09, S.now + plan.lead)
            else
                Combat.cancel_blink()
            end
            return true
        end
        if not blink or S.now < S.blink_retry then return false end
        if max_enemies < 5 then
            local crowd = enemies_near(point, 850)
            if crowd > max_enemies then
                report_block(caster, "mc_reason_blink_crowd", crowd)
                return false
            end
        end
        if #units > 1 and ui.preblink:Get() and ui.combo_spells:Get("poof") and not immune(target) then
            local lead = 0.22 + jump_delay(caster, point)
            plan = { caster = caster, item = blink, target = target, poofs = {}, impact = math.huge, lead = lead }
            for _, u in ipairs(units) do
                local a = u ~= caster and NPC.GetAbility(u, K.POOF)
                if
                    a
                    and u ~= S.combo_cover
                    and (not ui.safe_combo:Get() or Unit.hp_pct(target) > 18 or #plan.poofs == 0)
                    and Combat.can_join(u, point, poof_time(a), true)
                    and (u ~= S.main or ui.combo_main_join:Get())
                    and not needs_rescue(u)
                    and not Rescue.reserve_escape_poof(u, a)
                    and not Rescue.hex_threat(u)
                    and Rescue.poof_window(u, a, Unit.hp_pct(u))
                    and not (record(u).forecast and record(u).forecast.soon and record(u).forecast.soon > 25)
                    and poof(u, caster, "mcl_prepoof")
                then
                    local start_grace = 0.16
                        + math.min(0.45, NPC.GetTimeToFace(u, caster) or 0)
                        + math.min(0.3, NetChannel.GetAvgLatency() or 0)
                    local impact = S.now + poof_time(a)
                    plan.poofs[#plan.poofs + 1] = {
                        u = u,
                        a = a,
                        start_by = S.now + start_grace,
                        impact = impact,
                        held_until = record(u).until_at,
                    }
                    plan.impact = math.min(plan.impact, impact)
                    record(u).precast = plan
                end
            end
            if #plan.poofs > 0 then
                plan.jump_at = math.max(S.now + 0.04, plan.impact - lead)
                S.blink = plan
                return true
            end
        end
        return Rescue.safe_arrival(caster, point, jump_delay(caster, point))
            and Combat.send_blink(caster, blink, point)
    end
    local function join_target(units, u, a, future, radius, duration)
        if u == S.main and not ui.combo_main_join:Get() then return end
        local best, shortest = nil, radius
        for _, other in ipairs(units) do
            if other ~= u and distance(pos(other), future) < radius then
                local landing = Rescue.poof_landing(u, other, a)
                local d = distance(landing, future)
                if d < shortest and Combat.can_join(u, landing, duration, true) then
                    best, shortest = other, d
                end
            end
        end
        return best
    end
    function Combat.poof_hit_damage(enemy, a)
        local kind = Ability.GetDamageType(a)
        local value = poof_damage(a)
        if kind == Enum.DamageTypes.DAMAGE_TYPE_PURE then return value end
        if kind == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then return value * NPC.GetArmorDamageMultiplier(enemy) end
        return value * NPC.GetMagicalArmorDamageMultiplier(enemy)
    end
    local function worth_poof(u, enemy, a, hits)
        if
            not ui.combo_poof_dps:Get()
            or state(u, M.MODIFIER_STATE_DISARMED)
            or state(enemy, M.MODIFIER_STATE_ATTACK_IMMUNE)
        then
            return true
        end
        local spell = Combat.poof_hit_damage(enemy, a) * hits
        local attack_damage = (NPC.GetTrueDamage(u) + NPC.GetTrueMaximumDamage(u))
            * 0.5
            * NPC.GetArmorDamageMultiplier(enemy)
        local passive = NPC.GetAbility(u, K.RANSACK)
        if passive and Ability.GetLevel(passive) > 0 and not state(u, M.MODIFIER_STATE_PASSIVES_DISABLED) then
            attack_damage = attack_damage + special(passive, "health_steal_heroes")
        end
        local range = NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(enemy)
        local walk = math.max(0, distance(pos(u), pos(enemy)) - range) / math.max(1, NPC.GetMoveSpeed(u))
        return spell >= attack_damage * NPC.GetAttacksPerSecond(u) * math.max(0, poof_time(a) - walk)
    end
    local controls = { item_sheepstick = true, item_abyssal_blade = true, item_rod_of_atos = true, item_gungir = true }
    local offensive_items = {
        "item_sheepstick",
        "item_abyssal_blade",
        "item_bloodthorn",
        "item_orchid",
        "item_disperser",
        "item_diffusal_blade",
        "item_gungir",
        "item_rod_of_atos",
        "item_harpoon",
        "item_ethereal_blade",
    }
    local function breaker_wait(u, a, name, target)
        local speed = (name == "item_harpoon" or name == "item_ethereal_blade") and special(a, "projectile_speed") or 0
        local travel = speed > 0 and distance(pos(u), pos(target)) / speed or 0
        if name == "item_rod_of_atos" and travel == 0 then travel = 1.15 end
        return travel
            + (Ability.GetCastPoint(a, true) or 0)
            + (NPC.GetTimeToFace(u, target) or 0)
            + (NetChannel.GetAvgLatency() or 0)
            + 0.25
    end
    local function offensive_item(units, name, target, breaking, locked)
        if not ui.items:Get(name) then return false end
        local ground = name == "item_gungir"
        if not ground and NPC.HasModifier(target, "modifier_item_lotus_orb_active") then return false end
        local target_low = Unit.hp_pct(target) <= 35
        local hard_cc = name == "item_sheepstick" or name == "item_abyssal_blade"
        if
            not breaking
            and (
                (
                    controls[name]
                    and not (hard_cc and target_low)
                    and (locked > 0.25 or state(target, M.MODIFIER_STATE_HEXED))
                )
                or ((ground or name == "item_rod_of_atos") and Orders.net_in_flight(target))
                or (name == "item_ethereal_blade" and state(target, M.MODIFIER_STATE_ATTACK_IMMUNE))
                or ((name == "item_orchid" or name == "item_bloodthorn") and NPC.IsSilenced(target))
            )
        then
            return false
        end
        for _, u in ipairs(units) do
            local a = enabled_item(u, name, false)
            if
                a
                and (
                    not immune(target)
                    or (Ability.GetTargetFlags(a) & Enum.TargetFlags.DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES) ~= 0
                    or Ability.GetImmunityType(a) == Enum.ImmunityTypes.SPELL_IMMUNITY_ENEMIES_YES
                )
            then
                if ground then
                    if use_item(u, name, nil, pos(target), true, "mcl_combo_ground") then return true end
                elseif
                    (breaking or name ~= "item_harpoon" or distance(pos(u), pos(target)) > 320)
                    and use_item(u, name, target, nil, true, "mcl_combo_item")
                then
                    if breaking then
                        S.linken_pending[index(target)] = {
                            unit = target,
                            caster = u,
                            ability = a,
                            expires = S.now + breaker_wait(u, a, name, target),
                        }
                    end
                    return true
                end
            end
        end
        return false
    end
    function Combat.priority_bkb(units)
        if not ui.safe_combo:Get() or not ui.combo_bkb:Get() or S.now < S.save_item_until then return false end
        for _, u in ipairs(units) do
            if u ~= S.combo_cover and free(u) and not immune(u) and NPC.GetItem(u, "item_black_king_bar", true) then
                local r = record(u)
                local f = r.forecast
                if (f and f.blockable_control and f.blockable_control <= 0.35) or Rescue.bkb_threat(u, r) then
                    if use_item(u, "item_black_king_bar", nil, nil, false, "mcl_combo_bkb", true) then
                        S.item_until = math.max(S.item_until, S.now + 0.12)
                        return true
                    end
                end
            end
        end
        return false
    end
    local function combo_items(units, target)
        if S.now < S.item_until then return end
        local linken = NPC.IsLinkensProtected(target)
        local id = index(target)
        local pending = S.linken_pending[id]
        local locked = control(target)
        if linken then
            if not pending or pending.unit ~= target or S.now >= pending.expires then
                for _, name in ipairs(ui.linkens:ListEnabled()) do
                    if offensive_item(units, name, target, true, locked) then return end
                end
            end
            if offensive_item(units, "item_gungir", target, false, locked) then return end
        else
            S.linken_pending[id] = nil
            for _, name in ipairs(offensive_items) do
                if offensive_item(units, name, target, false, locked) then return end
            end
        end
        if ui.combo_bkb:Get() then
            local near = 0
            for _, entry in ipairs(S.enemies) do
                if (not ui.safe_combo:Get() or entry.real) and targetable(entry.u) and distance(entry.pos, pos(target)) <= 900 then near = near + 1 end
            end
            if near >= ui.combo_bkb_enemies:Get() or Unit.hp_pct(S.main) <= ui.combo_bkb_hp:Get() then
                for _, u in ipairs(units) do
                    if (not ui.safe_combo:Get() or distance(pos(u), pos(target)) <= 1100) and use_item(u, "item_black_king_bar", nil, nil, false, "mcl_combo_bkb", true) then return end
                end
            end
        end
        for _, u in ipairs(units) do
            local d = distance(pos(u), pos(target))
            if
                d < 850
                and not NPC.HasModifier(u, "modifier_item_mjollnir_shield")
                and use_item(u, "item_mjollnir", u, nil, true, "mcl_shield")
            then
                return
            end
            if
                d < 450
                and (
                    use_item(u, "item_manta", nil, nil, true, "mcl_manta")
                    or use_item(u, "item_blade_mail", nil, nil, true, "mcl_mail")
                )
            then
                return
            end
            if d < 1400 and use_item(u, "item_phase_boots", nil, nil, true, "mcl_phase") then return end
        end
    end
    local function choose_fling_pair(units, target)
        local slow = remaining(target, K.MOD_FLING_SLOW)
        local candidate, ally, best_score
        for _, carrier in ipairs(units) do
            local ability = NPC.GetAbility(carrier, K.CARRY)
            if
                free(carrier)
                and castable(carrier, ability)
                and (Ability.GetBehavior(ability) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) ~= 0
                and Unit.hp_pct(carrier) > ui.save_shard_hp:Get() + 8
            then
                local release = NPC.GetAbility(carrier, K.FLING)
                local range = fling_range(carrier, release, ability)
                if range > 0 and distance(pos(carrier), pos(target)) <= range then
                    local pickup_range = reach(carrier, ability)
                    local lead = fling_lead(carrier, release, target)
                        + (Ability.GetCastPoint(ability, true) or 0)
                        + 0.15
                    for _, other in ipairs(units) do
                        if
                            other ~= carrier
                            and free(other)
                            and Unit.hp_pct(other) > ui.save_shard_hp:Get() + 8
                            and not avoid_mail(other, target)
                        then
                            local d = distance(pos(other), pos(carrier))
                            local walk = math.max(0, d - pickup_range) / math.max(1, NPC.GetMoveSpeed(other))
                            if d <= 900 and slow <= lead + walk and (not best_score or d < best_score) then
                                candidate, ally, best_score = carrier, other, d
                            end
                        end
                    end
                end
            end
        end
        if candidate then return { carrier = candidate, ally = ally, target = target, expires = S.now + 3 } end
    end
    function Combat.reserve_shard(target)
        return ui.safe_combo:Get() and ui.save_shard:Get() and enemies_near(pos(target), 900) >= 3
    end
    local function combo_pickup(units, target)
        if Combat.reserve_shard(target) then
            S.fling_pair = nil
            return
        end
        if S.shard_danger or S.finish_by_attack or S.finish_cast or Combat.exposed(pos(target)) or #units < 2 or not ui.combo_fling:Get() or immune(target) then
            S.fling_pair = nil
            return
        end
        if S.fling_flight and S.fling_flight.target == target and S.fling_flight.arrival > S.now then return end
        for _, claim in pairs(S.carries) do
            if claim.mode == "combo" then return end
        end
        local pair = S.fling_pair
        if
            pair
            and (
                pair.target ~= target
                or not in_group(units, pair.carrier)
                or not in_group(units, pair.ally)
                or Unit.hp_pct(pair.carrier) <= ui.save_shard_hp:Get() + 8
                or Unit.hp_pct(pair.ally) <= ui.save_shard_hp:Get() + 8
            )
        then
            S.fling_pair, pair = nil, nil
        end
        if pair and S.now >= pair.expires then
            S.fling_pair, S.fling_retry = nil, S.now + 0.6
            return
        end
        if not pair then
            if S.now < (S.fling_retry or -math.huge) then return end
            pair = choose_fling_pair(units, target)
            if not pair then return end
            S.fling_pair = pair
        end
        local candidate, ally = pair.carrier, pair.ally
        local carry = NPC.GetAbility(candidate, K.CARRY)
        if
            not castable(candidate, carry)
            or distance(pos(candidate), pos(target)) > fling_range(candidate, NPC.GetAbility(candidate, K.FLING), carry)
            or not commandable(ally)
        then
            S.fling_pair = nil
            return
        end
        if distance(pos(candidate), pos(ally)) <= reach(candidate, carry) then
            if not Combat.fling_aim(candidate, ally, NPC.GetAbility(candidate, K.FLING), target) then
                S.fling_pair = nil
                return
            end
            if free(ally) and pickup(candidate, ally, "combo", target) then S.fling_pair = nil end
        else
            if state(ally, M.MODIFIER_STATE_ROOTED) then
                S.fling_pair = nil
                return
            end
            if NPC.IsRunning(candidate) and free(candidate) and record(candidate).last_order ~= "mcl_fling_wait" then
                issue(candidate, order.DOTA_UNIT_ORDER_HOLD_POSITION, nil, nil, nil, "mcl_fling_wait")
                record(candidate).last_order = "mcl_fling_wait"
            end
            move(ally, pos(candidate), "mcl_fling_approach")
        end
        return candidate, ally
    end
    local function choose_bodyblocker(units, target, point, next_net, locked)
        if not ui.combo_bodyblock:Get() or #units < 2 or locked > 0.15 or not NPC.IsRunning(target) then return end
        local rot = Entity.GetRotation(target)
        local forward = rot and rot:GetForward()
        if not forward then return end
        local target_hull = NPC.GetHullRadius(target) or 24
        local best, best_pos, best_dist
        for _, u in ipairs(units) do
            local r = record(u)
            if
                u ~= S.main
                and u ~= next_net
                and r
                and not r.carry
                and free(u)
                and not state(u, M.MODIFIER_STATE_ROOTED)
                and Unit.hp_pct(u) > ui.save_poof_hp:Get() + 10
            then
                local block_pos = point + forward * (target_hull + (NPC.GetHullRadius(u) or 24) + 85)
                local d = distance(pos(u), block_pos)
                if d <= 520 and (not best_dist or d < best_dist) then
                    best, best_pos, best_dist = u, block_pos, d
                end
            end
        end
        return best, best_pos
    end
    local function poof_candidate(u, units, target, point, locked, next_net, net_travel)
        local a = NPC.GetAbility(u, K.POOF)
        if not a or Ability.GetLevel(a) < 1 then return false end
        local duration = poof_time(a)
        if u == next_net and locked <= duration + (net_travel or 0) + Orders.net_overlap() then
            trace_combo_spell("Poof", "reserved_for_net", nil, u)
            return false
        end
        local reserved, reserve_reason = Rescue.reserve_escape_poof(u, a)
        if ui.rescue_trace:Get() then
            record(u).rescue_reserve = reserve_reason
            Trace.rescue_change(
                u,
                "poof_reserve",
                reserve_reason,
                string.format("reserved=%s reason=%s hp=%.0f%%", tostring(reserved), reserve_reason, Unit.hp_pct(u))
            )
        end
        if reserved then
            trace_combo_spell("Poof", "reserved_for_escape", nil, u)
            return false
        end
        if Rescue.hex_threat(u) or not Rescue.poof_window(u, a, Unit.hp_pct(u)) then
            trace_combo_spell("Poof", "unsafe_cast", nil, u)
            return false
        end
        if not Unit.can_cast(u, a) or state(u, M.MODIFIER_STATE_ROOTED) then
            local reason = Ability.GetCooldown(a) > 0 and "cooldown"
                or (NPC.GetMana(u) < Ability.GetManaCost(a) and "no_mana" or "unavailable")
            trace_combo_spell("Poof", reason, nil, u)
            return
        end
        local radius = special(a, "radius") + NPC.GetHullRadius(target)
        local future = projected_position(target, point, duration, locked)
        local dest = distance(pos(u), future) <= radius and u or join_target(units, u, a, future, radius, duration)
        if not dest then
            trace_combo_spell("Poof", "target_outside_impact", nil, u)
            return
        end
        local hits = dest == u and 2 or 1
        return { unit = u, a = a, dest = dest, duration = duration, hits = hits,
            damage = Combat.poof_hit_damage(target, a) * hits }
    end

    function Combat.poof_plan(units, target, point, locked, next_net, net_travel)
        local plan = { candidates = {}, pending = 0, total = 0, delay = 0 }
        local hp = Entity.GetHealth(target)
        local regen = math.max(0, NPC.GetHealthRegen(target) or 0)
        for _, u in ipairs(S.units) do
            local cast = record(u).combat_poof
            if cast and cast.target == target and not cast.abort_prepoof and alive(u)
                and Entity.IsEntity(cast.ability) and S.now < cast.expires
                and (Ability.IsInAbilityPhase(cast.ability) or Ability.IsChannelling(cast.ability)
                    or (not cast.started and cast.confirm_by and S.now < cast.confirm_by
                        and Ability.GetCooldown(cast.ability) <= 0 and commandable(u)
                        and not NPC.IsSilenced(u) and not manually_controlled(record(u)))) then
                local left = math.max(0, cast.held_until - S.now - 0.08)
                local future = projected_position(target, point, left, locked)
                local radius = special(cast.ability, "radius") + NPC.GetHullRadius(target)
                local hits = distance(pos(u), future) <= radius and 1 or 0
                local landing = alive(cast.dest) and Rescue.poof_landing(u, cast.dest, cast.ability, left)
                if landing and distance(landing, future) <= radius then hits = hits + 1 end
                if hits > 0 then
                    plan.pending = plan.pending + hits * Combat.poof_hit_damage(target, cast.ability)
                    plan.delay = math.max(plan.delay, left)
                end
            end
        end
        plan.total = plan.pending
        plan.need = hp + regen * plan.delay
        if plan.pending >= plan.need then return plan end
        for _, u in ipairs(units) do
            if free(u) and not record(u).combat_poof then
                local c = poof_candidate(u, units, target, point, locked, next_net, net_travel)
                if c then
                    local retry = record(u).combo_retry
                    if retry and retry.target == target and S.now <= retry.expires then c.retry = retry end
                    plan.candidates[u] = c
                    plan.total = plan.total + c.damage
                    plan.delay = math.max(plan.delay, c.duration)
                end
            end
        end
        plan.need = hp + regen * plan.delay
        plan.lethal = plan.total >= plan.need
        return plan
    end

    function Combat.priority_poof(c, target, locked)
        if not c then return false end
        local retry = c.retry and c.retry.target == target and S.now <= c.retry.expires
        return (locked >= c.duration or retry) and c.damage > 0
            and (c.dest ~= c.unit or worth_poof(c.unit, target, c.a, c.hits))
    end

    local function combo_poof(c, target, target_hp, plan)
        if not c or plan.pending >= plan.need then return false end
        local u, a, dest = c.unit, c.a, c.dest
        local finish = plan.lethal
        if not finish and u == dest and not worth_poof(u, target, a, c.hits) then
            trace_combo_spell("Poof", "attacks_have_higher_dps", nil, u)
            return false
        end
        local tag = dest == u and (finish and "mcl_finish" or "mcl_damage")
            or (finish and "mcl_finish_gather" or "mcl_join")
        if poof(u, dest, tag) then
            plan.pending = plan.pending + c.damage
            if finish then
                trace_combo_spell("Poof", "finish_damage", string.format(
                    " caster=%d target=%d hp=%.0f need=%.0f total=%.0f committed=%.0f lock=%.2f",
                    index(u), index(target), Entity.GetHealth(target),
                    plan.need, plan.total, plan.pending, control(target)), u)
            end
            local r = record(u)
            track_poof(r, a, target, dest)
            if c.retry and r.combat_poof then r.combat_poof.retried = true end
            r.combo_retry = nil
            trace_combo_spell("Poof", dest == u and "self_cast_sent" or "join_cast_sent", nil, u)
            if tag == "mcl_finish" then trace_combo_spell("Poof", "finish_low_hp", nil, u) end
            return true
        end
        local reason = "order_blocked"
        if Ability.GetAltCastState(a) then
            reason = "alt_cast_on"
        elseif Ability.GetCooldown(a) > 0 then
            reason = "cooldown"
        elseif NPC.GetMana(u) < Ability.GetManaCost(a) then
            reason = "no_mana"
        end
        trace_combo_spell("Poof", reason, nil, u)
        return false
    end

    local function attack_or_approach(u, target, point)
        if Combat.exposed(point)
            and distance(pos(u), point) > NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(target) then
            Combat.stop_chase(u)
            return
        end
        if ui.hit_run:Get() and Orders.hit_run(u, target) then return end
        if not state(target, M.MODIFIER_STATE_ATTACK_IMMUNE) and not state(u, M.MODIFIER_STATE_DISARMED) then
            attack(u, target, "mcl_attack")
        elseif
            distance(pos(u), point) > NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(target)
        then
            move(u, point, "mcl_combo_approach")
        end
    end

    function Combat.supported(units, u, point)
        if not ui.safe_combo:Get() or not ui.safe_chase:Get() then return true end
        if ui.combo_who:Get() == 1 and S.sel[index(u)] then return true end
        if u == S.main then
            if not S.main_engaged then return true end
            for _, ally in ipairs(units) do
                if ally ~= u and ally ~= S.combo_cover and not absent(ally)
                    and not Unit.is_saving(ally, S.now) and not record(ally).escape_cast
                    and distance(pos(u), pos(ally)) <= 700 then return true end
            end
            return false
        end
        local here = pos(u)
        local d = distance(here, point)
        if d <= NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) and targetable(S.target)
            and not NPC.IsRunning(S.target) and not needs_rescue(u) then return true end
        for _, other in ipairs(units) do
            if other ~= u and other ~= S.combo_cover and not absent(other)
                and not Unit.is_saving(other, S.now) and not record(other).escape_cast then
                local ally = pos(other)
                local gap = distance(ally, point)
                if distance(here, ally) <= 650 and (gap <= 450 or (gap <= d + 220
                    and (NPC.IsRunning(other) or NPC.IsAttacking(other) or record(other).combat_poof
                        or record(other).last_order == "mcl_search"))) then
                    return true
                end
            end
        end
        return false
    end

    function Combat.run(held)
        if not held then
            if S.combo_held then
                S.release_until = S.now + 0.45
                S.combo_held = nil
            end
            if S.release_until and S.now <= S.release_until then
                for _, u in ipairs(S.units) do Combat.stop_chase(u) end
            end
            S.combo_cover, S.combo_crowd, S.finish_cast, S.finish_by_attack = nil, nil, nil, nil
            S.main_engaged = nil
            Combat.cancel_blink()
            S.target, S.target_last_pos, S.fling_pair, S.lost_at = nil, nil, nil, nil
            S.fog_net = nil
            if S.has_combo_override or S.has_recovery_hold then
                for _, r in pairs(S.records) do
                    r.combo_override, r.recover_hold, r.shard_pressure, r.dig_rejoin = nil, nil, nil, nil
                end
                S.has_combo_override, S.has_recovery_hold = nil, nil
            end
            return false
        end
        S.combo_held, S.release_until = true, nil
        if ui.safe_combo:Get() and targetable(S.target) and NPC.IsIllusion(S.target) then
            local hero = Combat.under_cursor()
            if hero and not NPC.IsIllusion(hero) then
                Combat.cancel_blink("mc_reason_blink_target")
                S.target, S.fling_pair = hero, nil
            end
        end
        if not ui.safe_combo:Get() or not ui.combo_spells:Get("poof") then S.combo_cover = nil end
        if not targetable(S.target) then
            local prev = S.target
            Combat.cancel_blink("mc_reason_blink_target")
            S.fling_pair = nil
            if prev then
                for _, r in pairs(S.records) do
                    if r.last_target == prev and r.last_order ~= "mcl_attack" then
                        r.last_target = nil
                    end
                end
            end
            if alive(prev) and (Entity.IsDormant(prev) or not NPC.IsVisible(prev)) then
                S.lost_at = S.lost_at or S.now
                if S.now - S.lost_at < ui.fog_time:Get() * 0.001 then
                    local last_pos = S.target_last_pos
                    if last_pos then
                        local searchers = participants(last_pos)
                        if #searchers < 3 then S.combo_cover = nil end
                        if not S.fog_net and ui.combo_spells:Get("net") then
                            local flight = S.net_flights[index(prev)]
                            if flight and flight.target == prev and flight.arrival > S.now
                                and (flight.hit or (Entity.IsEntity(flight.skill) and Ability.GetCooldown(flight.skill) > 0)) then
                                S.fog_net = true
                            elseif not Orders.net_in_flight(prev) then
                                net_at(searchers, nil, last_pos, "mcl_combo_net", true, nil, prev)
                            end
                        end
                        for _, u in ipairs(searchers) do
                            if u == S.combo_cover or Combat.exposed(last_pos)
                                or not Combat.supported(searchers, u, last_pos) then
                                Combat.stop_chase(u)
                            elseif free(u) and distance(pos(u), last_pos) > 160 then
                                move(u, last_pos, "mcl_search")
                            end
                        end
                    end
                    return true
                end
            end
            S.target = Combat.under_cursor()
        end
        S.lost_at, S.fog_net = nil, nil
        local target = S.target
        if target then
            S.target_last_pos = pos(target)
        else
            S.combo_cover = nil
            S.target_last_pos = nil
        end
        local point = S.target_last_pos or Input.GetWorldCursorPos()
        if not point then return true end
        local units = participants(point)
        if not target then
            if ui.combo_spells:Get("net") then trace_combo_spell("Earthbind", "no_target") end
            for _, u in ipairs(units) do
                if Combat.exposed(point) or not Combat.supported(units, u, point) then
                    Combat.stop_chase(u)
                else
                    move(u, point, "mcl_search")
                end
            end
            return true
        end
        for i = #units, 1, -1 do
            local u = units[i]
            if avoid_mail(u, target) then
                if state(u, M.MODIFIER_STATE_ROOTED) and free(u) and NPC.IsAttacking(u) then
                    issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_stop_mail")
                    record(u).until_at = S.now + 0.2
                else
                    move(u, offset(pos(u), point, -420), "mcl_bm_retreat")
                end
                table.remove(units, i)
            end
        end
        S.combo_crowd = ui.safe_combo:Get() and enemies_near(point, 1000) or 0
        S.combo_cover = Combat.reserve_clone(units, point)
        for i, u in ipairs(units) do
            if u == S.main then
                if distance(pos(u), point) <= 900 then
                    for _, ally in ipairs(units) do
                        if ally ~= u and ally ~= S.combo_cover and distance(pos(u), pos(ally)) <= 700 then
                            S.main_engaged = true
                            break
                        end
                    end
                end
                if not Combat.supported(units, u, point) then
                    Combat.stop_chase(u)
                    if S.blink and S.blink.caster == u then Combat.cancel_blink() end
                    table.remove(units, i)
                end
                break
            end
        end
        S.finish_by_attack = Combat.attacks_finish(units, target)
        S.finish_cast = false
        if ui.safe_combo:Get() and ui.combo_spells:Get("poof") and not immune(target) then
            for _, u in ipairs(S.units) do
                local active = record(u).combat_poof
                if active and active.target == target then
                    local pending = Combat.poof_plan(EMPTY, target, point, control(target))
                    S.finish_cast = pending.pending >= pending.need
                    break
                end
            end
        end
        if Combat.exposed(point) then
            for _, u in ipairs(units) do
                if u ~= S.combo_cover and distance(pos(u), point) > NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(target) then
                    Combat.stop_chase(u)
                end
            end
        end
        if not S.blink and Combat.priority_bkb(units) then
            if S.combo_cover then Combat.stop_chase(S.combo_cover) end
            return true
        end
        local net_enabled = ui.combo_spells:Get("net")
        local had_pair = S.fling_pair ~= nil
        local net_checked = net_enabled and not had_pair and not S.blink and escaping(target, point, units)
        local net_sent, next_net, net_travel
        if net_checked then
            net_sent, next_net, net_travel = net_at(units, target, point, "mcl_combo_net", true)
        end
        if not net_sent and (S.blink or (not S.finish_by_attack and not S.finish_cast)) and blink_step(units, target) then
            if S.combo_cover then Combat.stop_chase(S.combo_cover) end
            if net_enabled and not net_checked then trace_combo_spell("Earthbind", "blink_sequence") end
            return true
        end
        if net_enabled and not had_pair and not net_checked then
            net_sent, next_net, net_travel = net_at(units, target, point, "mcl_combo_net", true)
        end
        if S.combo_cover then
            for i = #units, 1, -1 do
                if units[i] == S.combo_cover then table.remove(units, i) break end
            end
        end
        if net_enabled and had_pair then
            if S.combo_cover then units[#units + 1] = S.combo_cover end
            net_sent, next_net, net_travel = net_at(units, target, point, "mcl_combo_net", true)
            if S.combo_cover then units[#units] = nil end
        end
        if S.combo_cover then Combat.stop_chase(S.combo_cover) end
        local poof_enabled = ui.combo_spells:Get("poof")
        local spell_immune = immune(target)
        local target_hp = Unit.hp_pct(target)
        if poof_enabled and spell_immune then trace_combo_spell("Poof", "target_immune") end
        local locked = control(target)
        if net_sent and S.finish_by_attack then S.finish_by_attack = Combat.attacks_finish(units, target) end
        local can_plan = poof_enabled and not spell_immune and not Combat.exposed(point)
        local plan
        if can_plan and not S.finish_by_attack then
            plan = Combat.poof_plan(units, target, point, locked, next_net, net_travel)
        end
        if plan and (plan.lethal or plan.pending >= plan.need) then
            S.fling_pair = nil
        else
            local carrier, ally, prioritize
            if plan then
                for _, c in pairs(plan.candidates) do
                    if Combat.priority_poof(c, target, locked) then prioritize = true break end
                end
            end
            if prioritize then
                S.fling_pair = nil
            else
                carrier, ally = combo_pickup(units, target)
            end
            if carrier then
                for i = #units, 1, -1 do
                    if units[i] == carrier or units[i] == ally then table.remove(units, i) end
                end
            end
            combo_items(units, target)
            locked = control(target)
            if S.finish_by_attack then S.finish_by_attack = Combat.attacks_finish(units, target) end
            if can_plan and not S.finish_by_attack then
                plan = Combat.poof_plan(units, target, point, locked, next_net, net_travel)
            end
        end
        if plan and plan.lethal then
            for hits = 2, 1, -1 do
                for _, u in ipairs(units) do
                    local c = plan.candidates[u]
                    if c and c.hits == hits and plan.pending < plan.need and free(u) then
                        combo_poof(c, target, target_hp, plan)
                        plan.candidates[u] = nil
                    end
                end
            end
        end
        local blocker, block_pos
        if not S.finish_by_attack and not (plan and (plan.lethal or plan.pending >= plan.need)) and not Combat.exposed(point) then
            blocker, block_pos = choose_bodyblocker(units, target, point, next_net, locked)
            if block_pos and (Combat.exposed(block_pos) or not Combat.supported(units, blocker, block_pos)) then blocker = nil end
        end
        for _, u in ipairs(units) do
            if free(u) and not record(u).combat_poof then
                if u == blocker and block_pos and not (plan and Combat.priority_poof(plan.candidates[u], target, locked)) then
                    move(u, block_pos, "mcl_bodyblock")
                elseif
                    not plan or not combo_poof(plan.candidates[u], target, target_hp, plan)
                then
                    if Combat.supported(units, u, point) then
                        attack_or_approach(u, target, point)
                    else
                        Combat.stop_chase(u)
                    end
                end
            end
        end
        return true
    end
    function Combat.escape_after_cancel(u, hp, a)
        if not Rescue.can_save_poof(u) or not threatened(u) then return false end
        local dest
        if hp <= ui.save_poof_hp:Get() then
            dest = Rescue.escape_anchor(u) or retreat_destination(u, true)
        else
            dest = early_escape_destination(u, hp)
        end
        if not dest or not alive(dest) or not record(dest) or not Unit.can_cast(u, a) then return false end
        local skill, landing = prepare_poof(u, dest, "mcl_escape", false)
        return skill and landing and not Combat.exposed(landing)
            and Rescue.safe_arrival(u, landing, poof_time(skill), true)
    end
    function Combat.poof_has_hit(u, cast, remaining, landing)
        local origin = pos(u)
        local radius = special(cast.ability, "radius")
        if radius <= 0 then return true end
        for _, entry in ipairs(S.enemies) do
            local enemy = entry.u
            if (entry.real or enemy == cast.target) and targetable(enemy) and not immune(enemy) and not avoid_mail(u, enemy) then
                local point = projected_position(enemy, entry.pos, remaining, control(enemy))
                local reach = radius + NPC.GetHullRadius(enemy)
                if distance(origin, point) <= reach or (landing and distance(landing, point) <= reach) then
                    cast.miss_since = nil
                    return true
                end
            end
        end
        return false
    end
    function Combat.miss_confirmed(u, cast, target, remaining, landing)
        if not alive(target) then return true end
        local radius = special(cast.ability, "radius") + NPC.GetHullRadius(target)
        local point = pos(target)
        local gap = math.min(distance(pos(u), point), landing and distance(landing, point) or math.huge) - radius
        if gap > NPC.GetMoveSpeed(target) * remaining + 32 then return true end
        if gap <= 32 or remaining <= 0.12 or NPC.IsTurning(target) then
            cast.miss_since = nil
            return false
        end
        cast.miss_since = cast.miss_since or S.now
        return S.now - cast.miss_since >= 0.06
    end
    function Combat.protect_poofs()
        for _, u in ipairs(S.units) do
            local r = record(u)
            local retry = r and r.combo_retry
            if retry and (S.now > retry.expires or S.target ~= retry.target or not ui.combo_key:IsDown()
                or manually_controlled(r) or r.escape_cast or r.carry or not alive(u)
                or Unit.is_saving(u, S.now)) then r.combo_retry = nil end
            local cast = r and r.combat_poof
            if cast and not manually_controlled(r) then
                if not alive(u) or S.now >= cast.expires or not Entity.IsEntity(cast.ability) then
                    r.combat_poof = nil
                elseif r.escape_cast or Unit.teleporting(u) then
                    r.combat_poof = nil
                elseif cast.abort_prepoof and (Ability.IsInAbilityPhase(cast.ability)
                    or Ability.IsChannelling(cast.ability)
                    or (cast.pending_stop and S.now < cast.pending_stop and Ability.GetCooldown(cast.ability) <= 0)) then
                    if Ability.IsInAbilityPhase(cast.ability) or Ability.IsChannelling(cast.ability) then
                        cast.started, cast.pending_stop = true, nil
                    end
                    if S.now >= (cast.retry_at or -math.huge)
                        and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_abort_prepoof") then
                        cast.pending_stop, cast.retry_at = nil, S.now + 0.10
                        r.until_at = S.now + 0.04
                        r.save_until = math.max(r.save_until, S.now + 0.45)
                    end
                elseif Ability.IsInAbilityPhase(cast.ability) or Ability.IsChannelling(cast.ability) then
                    cast.started = true
                    local target = cast.target
                    local hp = Unit.hp_pct(u)
                    local dig = Rescue.emergency_dig(u, hp)
                    local time_left = math.max(0, r.until_at - S.now - 0.08)
                    local f = r.forecast
                    local cosmic_near = false
                    for _, z in ipairs(S.dodge_zones) do
                        if
                            z.circle
                            and (z.name == "bex_cosmic_horrors" or z.name == "bex_howling_mass")
                            and not immune(u)
                        then
                            local gap, hit, _, _, ends = Dodge.clearance(z, pos(u), NPC.GetHullRadius(u))
                            if gap < 0 and hit <= S.now + time_left + 0.15 and ends >= S.now then
                                cosmic_near = true
                                break
                            end
                        end
                    end
                    local control_soon = cosmic_near
                        or (f and f.control and f.control < time_left + 0.15)
                    local needs_dig = time_left >= 0.35
                        and dig
                        and Ability.GetLevel(dig) > 0
                        and castable(u, dig)
                        and (
                            Windguild.early_dig(r)
                            or (f and (f.soon or 0) >= hp)
                            or control_soon
                            or hp - recent_health_loss(u, hp) * (time_left + 0.25) <= 12
                        )
                    local needs_escape = not needs_dig
                        and (hp <= ui.save_poof_hp:Get() or control_soon)
                        and Combat.escape_after_cancel(u, hp, cast.ability)
                    local landing = alive(cast.dest) and Rescue.poof_landing(u, cast.dest, cast.ability, time_left)
                    local unsafe_landing = cast.dest ~= u and alive(cast.dest)
                        and ((landing and Combat.exposed(landing))
                            or (ui.safe_combo:Get() and not Rescue.safe_arrival(u, landing, time_left, true)))
                    if needs_dig or needs_escape or unsafe_landing then
                        local urgent = needs_dig or needs_escape
                        local tag = needs_dig and "mcl_abort_poof_for_dig"
                            or (needs_escape and "mcl_abort_poof_for_save" or "mcl_abort_damage_poof")
                        if issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, tag) then
                            r.until_at, r.combat_poof = S.now + (urgent and 0.04 or 0.10), nil
                            if urgent then
                                r.save_until = math.max(r.save_until, S.now + 0.45)
                                trace_combo_spell("Save", needs_dig and "cancel_poof_for_dig" or "cancel_poof_for_save")
                            else
                                trace_combo_spell("Poof", "unsafe_cast", nil, u)
                            end
                        end
                    elseif target and (not alive(target) or (time_left <= 0.30 and targetable(target)))
                        and not Combat.poof_has_hit(u, cast, time_left, landing)
                        and Combat.miss_confirmed(u, cast, target, time_left, landing)
                        and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_abort_damage_poof") then
                        r.until_at, r.combat_poof = S.now + 0.04, nil
                        trace_combo_spell("Poof", "no_target", nil, u)
                    elseif targetable(target) and avoid_mail(u, target) then
                        local radius = special(cast.ability, "radius") + NPC.GetHullRadius(target)
                        if
                            (
                                distance(pos(u), pos(target)) <= radius
                                or (landing and distance(landing, pos(target)) <= radius)
                            )
                            and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_abort_damage_poof")
                        then
                            r.until_at, r.combat_poof = S.now + 0.10, nil
                        end
                    end
                elseif cast.started or Ability.GetCooldown(cast.ability) > 0
                    or (cast.confirm_by and (S.now >= cast.confirm_by or not commandable(u) or NPC.IsSilenced(u))) then
                    if cast.started and not cast.retried and not cast.abort_prepoof
                        and cast.dest == u and cast.target and S.target == cast.target
                        and Ability.GetCooldown(cast.ability) <= 0 and S.now < cast.held_until - 0.10
                        and (not commandable(u) or NPC.IsSilenced(u)) and ui.combo_key:IsDown() then
                        r.combo_retry = {target = cast.target, expires = S.now + 3.0}
                    end
                    if r.until_at == cast.held_until and Ability.GetCooldown(cast.ability) <= 0 then
                        r.until_at = math.min(r.until_at, S.now + 0.04)
                    end
                    r.combat_poof = nil
                end
            end
        end
    end
    Combat.channel_priority = {
        enigma_black_hole = 5, bane_fiends_grip = 5, witch_doctor_death_ward = 5,
        crystal_maiden_freezing_field = 4, pudge_dismember = 4, shadow_shaman_shackles = 4,
        lich_sinister_gaze = 4, tinker_rearm = 3, warlock_upheaval = 3,
    }
    function Combat.interrupt_tp()
        if not ui.net_tp:Get() and not ui.net_channel:Get() then return end
        local candidates
        for _, entry in ipairs(S.enemies) do
            local enemy = entry.u
            if targetable(enemy) and not Orders.net_in_flight(enemy) then
                local left = remaining(enemy, K.MOD_TP)
                local priority, tag
                if left > 0 then
                    if ui.net_tp:Get() then priority, tag = 2, "mcl_tp_net" end
                elseif ui.net_channel:Get() and NPC.IsChannellingAbility(enemy) then
                    local ability = NPC.GetChannellingAbility(enemy)
                    if ability then
                        priority = Combat.channel_priority[Ability.GetName(ability)] or 1
                        left, tag = Orders.channel_left(enemy), "mcl_channel_net"
                    end
                end
                if tag and (not left or left > 0.06) then
                    candidates = candidates or {}
                    candidates[#candidates + 1] = { enemy = enemy, priority = priority, tag = tag, left = left }
                end
            end
        end
        if not candidates then return end
        table.sort(candidates, function(a, b)
            if a.priority ~= b.priority then return a.priority > b.priority end
            return (a.left or math.huge) < (b.left or math.huge)
        end)
        for _, c in ipairs(candidates) do
            if net_at(S.units, c.enemy, pos(c.enemy), c.tag, c.tag == "mcl_channel_net", c.left) then return end
        end
    end
    function Combat.hotkeys()
        if ui.farm_key:IsPressed() then ui.farm_enable:Set(not ui.farm_enable:Get()) end
        if ui.gather_weak and ui.gather_weak:IsPressed() then
            local weak = Unit.weakest()
            if weak and not Unit.is_anchor(weak) then
                for _, u in ipairs(S.units) do
                    if u ~= weak and free(u) and not Unit.is_anchor(u) and not Unit.is_saving(u, S.now) then
                        poof(u, weak, "mcl_gather_weak")
                    end
                end
            end
        end
        if ui.gather_anchor and ui.gather_anchor:IsPressed() and alive(S.anchor) and S.fountain
            and distance(pos(S.anchor), S.fountain) <= 410 then
            for _, u in ipairs(S.units) do
                if u ~= S.anchor and free(u) and not Unit.is_saving(u, S.now) then
                    poof(u, S.anchor, "mcl_gather_anchor")
                end
            end
        end
        if ui.cancel_poofs and ui.cancel_poofs:IsPressed() then
            for _, u in ipairs(S.units) do
                local a = NPC.GetAbility(u, K.POOF)
                if
                    a
                    and (Ability.IsInAbilityPhase(a) or Ability.IsChannelling(a))
                    and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_cancel_poof")
                then
                    local r = record(u)
                    if r then
                        r.until_at, r.precast, r.combat_poof, r.cast_guard = S.now + 0.12, nil, nil, nil
                        r.fountain_return = nil
                    end
                end
            end
        end
        if ui.select_free and ui.select_free:IsPressed() then
            local free_units = {}
            for _, u in ipairs(S.units) do
                if free(u) and not Unit.is_anchor(u) and not Unit.is_saving(u, S.now) then
                    free_units[#free_units + 1] = u
                end
            end
            if #free_units > 0 then select_units(free_units, false) end
        end
        if ui.all_home and ui.all_home:IsPressed() then
            for _, u in ipairs(S.units) do
                if free(u) and not Unit.is_anchor(u) and not Unit.is_saving(u, S.now) then
                    if
                        not (
                            S.anchor
                            and S.fountain
                            and not absent(S.anchor)
                            and distance(pos(S.anchor), S.fountain) <= 900
                            and poof(u, S.anchor, "mcl_all_home")
                        )
                    then
                        tp_home(u, true)
                    end
                end
            end
        end
        local gather, self_cast, cursor =
            ui.poof_gather:IsPressed(), ui.poof_self:IsPressed(), ui.poof_cursor:IsPressed()
        if ui.net_cursor:IsPressed() then
            local p = Input.GetWorldCursorPos()
            if p then net_at(S.units, nil, p, "mcl_cursor_net", false) end
        end
        if ui.net_spread and ui.net_spread:IsPressed() then
            local p = Input.GetWorldCursorPos()
            if p then
                local used = {}
                for i = 0, 7 do
                    local angle = i * math.pi / 4
                    local dist = 450
                    local point = Vector(p.x + dist * math.cos(angle), p.y + dist * math.sin(angle), p.z)
                    local caster = nil
                    for _, u in ipairs(S.units) do
                        if not used[u] and free(u) and not Unit.is_anchor(u) and not Unit.is_saving(u, S.now) then
                            local net = NPC.GetAbility(u, K.NET)
                            if net and castable(u, net) and Ability.GetLevel(net) > 0 then
                                caster = u
                                break
                            end
                        end
                    end
                    if caster then
                        used[caster] = true
                        net_at({ caster }, nil, point, "mcl_spread_net", false)
                    end
                end
            end
        end
        if not (gather or self_cast or cursor) then return end
        local dest = S.main
        if cursor then
            local point = Input.GetWorldCursorPos()
            if not point then return end
            dest = find_nearest(point, S.units, function(u) return not absent(u) end)
        elseif gather then
            for _, u in ipairs(Player.GetSelectedUnits(S.player) or EMPTY) do
                if Entity.IsEntity(u) and S.by_id[index(u)] == u and not absent(u) then
                    dest = u
                    break
                end
            end
        end
        local sent = {}
        for _, u in ipairs(S.units) do
            if
                not Unit.is_anchor(u)
                and not Unit.is_saving(u, S.now)
                and not absent(u)
                and (self_cast or (dest and u ~= dest))
            then
                if poof(u, self_cast and u or dest, "mcl_manual_poof") then sent[#sent + 1] = u end
            end
        end
        if cursor and (#sent > 0 or (dest and not absent(dest))) then
            if dest and not absent(dest) then sent[#sent + 1] = dest end
            select_units(sent, false)
        end
    end
end

do
    local function in_box(p, c, pad)
        local box = c.box
        if not box then return distance(p, c.pos) <= 290 + pad end
        return p.x >= box.min.x - pad and p.x <= box.max.x + pad and p.y >= box.min.y - pad and p.y <= box.max.y + pad
    end
    local function camps()
        if S.now - S.camps_at < 5 and #S.camps > 0 then return end
        S.camps_at, S.camps = S.now, {}
        for _, ent in ipairs(Camps.GetAll() or EMPTY) do
            local p = Entity.IsEntity(ent) and pos(ent)
            if p then
                local box = Camp.GetCampBox(ent)
                if box and box.min and box.max then
                    p = Vector((box.min.x + box.max.x) / 2, (box.min.y + box.max.y) / 2, p.z)
                else
                    box = nil
                end
                local tier = Camp.GetType(ent)
                S.camps[#S.camps + 1] = {
                    id = index(ent),
                    entity = ent,
                    pos = p,
                    box = box,
                    tier = tier,
                    ancient = tier == Enum.ECampType.ECampType_ANCIENT,
                    marker = Vector(p.x, p.y, p.z + 50),
                }
            end
        end
    end
    local function home_camp(p)
        local best, dmin, inside = nil, 640, false
        for _, c in ipairs(S.camps) do
            local d, contains = distance(p, c.pos), in_box(p, c, 0)
            if (contains and not inside) or (contains == inside and d < dmin) then
                best, dmin, inside = c.id, d, contains
            end
        end
        return best
    end
    local function gather_gold(rec, npc)
        local low, high = NPC.GetGoldBountyMin(npc), NPC.GetGoldBountyMax(npc)
        if low and high and low >= 0 and high >= low then
            rec.low, rec.high = rec.low + low, rec.high + high
            return low, high
        else
            rec.known = false
        end
    end
    local function fresh_camp()
        return {
            low = 0,
            high = 0,
            xp = 0,
            count = 0,
            total_hp = 0,
            attack_hp = 0,
            poof_factor = 0,
            fresh = true,
            is_ancient = false,
            known = true,
            seen_at = S.now,
            creeps = {},
            bounties = {},
        }
    end
    local function add_creep(rec, u)
        local hp = Entity.GetHealth(u)
        local physical = math.max(0.1, NPC.GetArmorDamageMultiplier(u))
        rec.creeps[#rec.creeps + 1] = u
        rec.count, rec.total_hp = rec.count + 1, rec.total_hp + hp
        rec.attack_hp = rec.attack_hp + hp / physical
        rec.poof_factor = rec.poof_factor + NPC.GetMagicalArmorDamageMultiplier(u) / physical
        local xp = NPC.GetBountyXP(u)
        if rec.xp and xp and xp >= 0 then
            rec.xp = rec.xp + xp
        else
            rec.xp = nil
        end
        return gather_gold(rec, u)
    end
    function script.OnNpcSpawned(u)
        if u then Combat.note_ward(u) end
        if
            not next(S.stack_watch)
            or not Entity.IsEntity(u)
            or Entity.GetTeamNum(u) ~= Enum.TeamNum.TEAM_NEUTRAL
            or not NPC.IsNeutral(u)
            or NPC.IsBoss(u)
            or NPC.GetOwnerNPC(u)
        then
            return
        end
        local t = GameRules.GetDOTATime(false, false)
        local point = pos(u)
        for _, watch in pairs(S.stack_watch) do
            if
                t >= watch.spawn - 0.1
                and t <= watch.spawn + 1.5
                and in_box(point, watch.camp, 0)
                and not watch.old[u]
            then
                watch.born[u] = true
            end
        end
    end
    local function observe_stack(c, rec, t)
        local watch = S.stack_watch[c.id]
        if not watch then return end
        if t > watch.spawn + 6 then
            S.stack_watch[c.id] = nil
            return
        end
        if not rec then return end
        local old, new = false, false
        for _, u in ipairs(rec.creeps) do
            if t < watch.spawn - 0.1 then watch.old[u] = true end
            old = old or watch.old[u]
            new = new or watch.born[u]
        end
        if t >= watch.spawn and old and new then
            S.stack_success[c.id] = S.now + 6
            S.stack_watch[c.id] = nil
        end
    end
    function Farm.gold_range(low, high)
        if low == nil then return "?" end
        return low == high and (low .. "g") or (low .. "-" .. high .. "g")
    end
    function Farm.scan()
        if not ui.farm_enable:Get() or S.now < S.next_camp_scan then return end
        if #S.units < 2 and ui.farm_who:Get() == 0 then return end
        camps()
        S.next_camp_scan = S.now + 0.35
        local dota_time = GameRules.GetDOTATime(false, false)
        local minute = math.floor(dota_time / 60)
        local totals, homes, waves = {}, {}, {}
        local include_waves, own_team = ui.farm_waves:Get(), Entity.GetTeamNum(S.main)
        for _, u in ipairs(NPCs.GetAll(Enum.UnitTypeFlags.TYPE_CREEP | Enum.UnitTypeFlags.TYPE_LANE_CREEP) or EMPTY) do
            if alive(u) and not Entity.IsDormant(u) and NPC.IsVisible(u) and not NPC.IsWaitingToSpawn(u) then
                local team = Entity.GetTeamNum(u)
                if
                    team == Enum.TeamNum.TEAM_NEUTRAL
                    and not NPC.IsBoss(u)
                    and (NPC.IsNeutral(u) or Windguild.call("is_neutral_creep", u) == true)
                then
                    local id = index(u)
                    local old = S.neutral_homes[id]
                    local cid = old and old.unit == u and old.camp or home_camp(pos(u))
                    if cid then
                        local home = old and old.unit == u and old
                            or { unit = u, camp = cid, name = NPC.GetUnitName(u), minute = minute }
                        homes[id] = home
                        local rec = totals[cid] or fresh_camp()
                        totals[cid] = rec
                        rec.is_ancient = rec.is_ancient or NPC.IsAncient(u)
                        local low, high = add_creep(rec, u)
                        rec.fresh = rec.fresh
                            and home.minute == minute
                            and Entity.GetHealth(u) >= Entity.GetMaxHealth(u) * 0.95
                        rec.bounties[#rec.bounties + 1] = { name = home.name, low = low, high = high }
                    end
                elseif
                    include_waves
                    and team ~= own_team
                    and team ~= Enum.TeamNum.TEAM_NEUTRAL
                    and (NPC.IsLaneCreep(u) or Windguild.call("is_lane_creep", u) == true)
                then
                    local p = pos(u)
                    for _, t in ipairs(S.own_towers) do
                        if distance(p, t) <= 1450 and safe(p, 1250) then
                            local wave
                            for _, w in ipairs(waves) do
                                if distance(p, w.pos) < 570 then
                                    wave = w
                                    break
                                end
                            end
                            if not wave then
                                wave = fresh_camp()
                                wave.pos = p
                                waves[#waves + 1] = wave
                            end
                            add_creep(wave, u)
                            break
                        end
                    end
                end
            elseif Entity.IsEntity(u) and Entity.IsDormant(u) then
                local id = index(u)
                local old = S.neutral_homes[id]
                if old and old.unit == u then homes[id] = old end
            end
        end
        S.neutral_homes, S.waves = homes, waves
        for _, c in ipairs(S.camps) do
            local rec, old = totals[c.id], S.camp_intel[c.id]
            c.team_clear, c.extra_stacks = false, 0
            if Entity.IsEntity(c.entity) and index(c.entity) == c.id then
                if not rec and type(Camp.IsKnownClear) == "function" then
                    c.team_clear = Camp.IsKnownClear(c.entity) == true
                end
                if not c.team_clear and type(Camp.GetKnownStackCount) == "function" then
                    local stacks = Camp.GetKnownStackCount(c.entity)
                    if type(stacks) == "number" and stacks > 0 and stacks < math.huge then
                        c.extra_stacks = math.floor(stacks)
                    end
                end
            end
            observe_stack(c, rec, dota_time)
            if rec then
                rec.gold = (rec.low + rec.high) / 2
                if rec.known then
                    rec.gold_label = Farm.gold_range(rec.low, rec.high)
                    local sample = S.camp_samples[c.id]
                    if
                        rec.gold > 0
                        and rec.fresh
                        and c.extra_stacks == 0
                        and not S.stack_watch[c.id]
                        and (S.stack_success[c.id] or -math.huge) < S.now
                        and (not sample or sample.tier ~= c.tier or sample.minute ~= minute or rec.count > sample.count)
                    then
                        local estimate = {
                            tier = c.tier,
                            minute = minute,
                            gold = rec.gold,
                            xp = rec.xp,
                            attack_hp = rec.attack_hp,
                            count = rec.count,
                            poof_factor = rec.poof_factor,
                        }
                        S.camp_samples[c.id], S.tier_samples[c.tier] = estimate, estimate
                    end
                end
                S.camp_intel[c.id], S.farm_cleared[c.id], S.farm_empty_seen[c.id] = rec, nil, nil
            elseif old then
                old.gold_label, old.creeps = nil, EMPTY
                old.bounties, old.tooltip_rows = nil, nil
                if S.now - old.seen_at > 50 or FogOfWar.IsPointVisible(c.pos) then S.camp_intel[c.id] = nil end
            end
        end
        local previous_runes = S.rune_claims or EMPTY
        S.runes, S.rune_claims = {}, {}
        if ui.farm_runes:Get() then
            for _, rune in ipairs(Runes.GetAll() or EMPTY) do
                if
                    Entity.IsEntity(rune)
                    and not Entity.IsDormant(rune)
                    and Rune.GetRuneType(rune) ~= Enum.RuneType.DOTA_RUNE_INVALID
                then
                    S.runes[#S.runes + 1] = rune
                    local id = index(rune)
                    local old = previous_runes[id]
                    S.rune_claims[id] = old and old.unit == rune and old or { unit = rune, tries = 0 }
                end
            end
        end
    end
    local function segment_distance_sq(p, a, dx, dy, len_sq)
        local x, y = p.x - a.x, p.y - a.y
        if len_sq >= 1 then
            local t = math.max(0, math.min(1, (x * dx + y * dy) / len_sq))
            x, y = x - t * dx, y - t * dy
        end
        return x * x + y * y
    end

    Farm.segment_distance_sq = segment_distance_sq
    function Farm.mark_ambush(point)
        local seconds = ui.farm_avoid:Get()
        if seconds == 0 then return end
        for _, zone in ipairs(S.ambushes) do
            if distance(zone.pos, point) < 550 then
                zone.expires = S.now + seconds
                return
            end
        end
        if #S.ambushes >= 16 then table.remove(S.ambushes, 1) end
        S.ambushes[#S.ambushes + 1] = { pos = Vector(point.x, point.y, point.z), expires = S.now + seconds }
        S.next_farm = S.now
    end

    function Farm.unsafe_area(point, radius)
        if not point then return true end
        for _, zone in ipairs(S.ambushes) do
            if zone.expires > S.now and distance(point, zone.pos) < (radius or 1100) then return true end
        end
        return false
    end

    function Farm.crosses_ambush(a, b, partial)
        if not b then return true end
        if #S.ambushes == 0 then return false end
        local dx, dy = b.x - a.x, b.y - a.y
        local length = dx * dx + dy * dy
        for _, zone in ipairs(S.ambushes) do
            if zone.expires > S.now then
                local p = zone.pos
                local start = distance(a, p)
                if start < 1100 then
                    if (not partial and distance(b, p) < 1100) or (a.x - p.x) * dx + (a.y - p.y) * dy < 0 then return true end
                elseif segment_distance_sq(p, a, dx, dy, length) < 1100 * 1100 then
                    return true
                end
            end
        end
        return false
    end

    function Farm.reserve_poof(point)
        if not ui.farm_guard:Get() then return false end
        if Farm.unsafe_area(point, 1650) or Farm.gank_near(point) then return true end
        for _, enemy in pairs(S.memory) do
            if enemy.real then
                local age = S.now - enemy.at
                local radius = age > 0.18 and 2250 or 1750
                if age <= 6 and distance(point, enemy.pos) < radius then return true end
            end
        end
        return false
    end

    function Farm.crowded(id, point, risk)
        if not S.farm_claims or not next(S.farm_claims) then return false end
        if (risk or 0) < 30 and not Farm.unsafe_area(point, 1800) and not Farm.reserve_poof(point) then return false end
        for other, goal in pairs(S.farm_claims) do
            if other ~= id and distance(point, goal) < 1050 then return true end
        end
        return false
    end
    function Farm.risk(point)
        if Farm.unsafe_area(point) then return 100 end
        if Farm.gank_near(point) or not safe(point, 1050) then return 100 end
        local risk = 0
        for _, enemy in pairs(S.memory) do
            local age = math.max(0, S.now - enemy.at)
            local d = distance(point, enemy.pos)
            if d < 2400 then
                local proximity = (2400 - d) / 1350
                risk = risk + 85 * proximity * math.max(0, 1 - age / 7.5)
            end
        end

        for _, tower in ipairs(S.enemy_towers) do
            if distance(point, tower) < 1450 then risk = risk + 25 end
        end
        return math.min(99, Utils.rint(risk))
    end

    function Farm.update_risks()
        if not ui.smart_farm:Get() then return end
        for _, c in ipairs(S.camps) do
            c.risk = Farm.risk(c.pos)
            c.safe, c.checked_at = c.risk < 100, S.now
        end
        for _, w in ipairs(S.waves) do
            w.risk = Farm.risk(w.pos)
        end
    end

    function Farm.weight(risk, weight) return 1 - math.min(0.95, (risk or 0) * weight) end

    local function route_safe(a, b, camp, retreating)
        if Farm.crosses_ambush(a, b) then return false end
        if Farm.gank_near(b, retreating and a) then return false end
        if camp then
            if camp.checked_at ~= S.now then
                camp.checked_at, camp.safe = S.now, safe(b, 1050)
            end
            if not camp.safe then return false end
        elseif not safe(b, 1050) then
            return false
        end
        local dx, dy = b.x - a.x, b.y - a.y
        local len_sq = dx * dx + dy * dy
        if S.enemy_fountain and segment_distance_sq(S.enemy_fountain, a, dx, dy, len_sq) < 2100 * 2100 then
            return false
        end
        for _, tower in ipairs(S.enemy_towers) do
            if segment_distance_sq(tower, a, dx, dy, len_sq) < 850 * 850 then return false end
        end
        for _, enemy in pairs(S.memory) do
            if segment_distance_sq(enemy.pos, a, dx, dy, len_sq) < 820 * 820 then return false end
        end
        return true
    end
    Farm.anchor_route = route_safe
    do
        local function widget(name) return Menu.Find("Creeps", "Main", "Creep Blocker", "Main", "General", name) end
        local function native()
            if not S.cb_key and S.now >= (S.cb_retry or -math.huge) then
                S.cb_retry = S.now + 2
                local enabled, key = widget("Enable"), widget("Key")
                if enabled and key and key:Type() == Enum.WidgetType.MenuBind then
                    S.cb_enable, S.cb_key, S.cb_skip = enabled, key, widget("Skip Range Creep")
                end
            end
            return S.cb_key and S.cb_enable:Get() and S.cb_key:IsDown()
        end
        function Block.cancel(id)
            local b = S.cb
            if not b then return end
            if id then
                b.ignore[id] = true
                b.tasks[id] = nil
            else
                S.cb = nil
            end
            S.next_farm = S.now
        end
        local function collect(b)
            local team = Entity.GetTeamNum(S.main)
            b.creeps = {}
            local skip = S.cb_skip and S.cb_skip:Get()
            for _, u in ipairs(NPCs.GetAll(Enum.UnitTypeFlags.TYPE_LANE_CREEP) or EMPTY) do
                if
                    alive(u)
                    and not Entity.IsDormant(u)
                    and Entity.GetTeamNum(u) == team
                    and NPC.IsLaneCreep(u)
                    and not NPC.IsWaitingToSpawn(u)
                    and not (skip and NPC.IsRanged(u))
                then
                    b.creeps[#b.creeps + 1] = u
                end
            end
            b.scan = S.now + 0.18
        end
        local function blocker(h, ux, uy, u, b, task)
            local hull = math.max(12, NPC.GetHullRadius(u) or 24)
            local best, score = nil, math.huge
            for _, c in ipairs(b.creeps) do
                if alive(c) and not Entity.IsDormant(c) and not NPC.IsAttacking(c) then
                    local p = pos(c)
                    local dx, dy = h.x - p.x, h.y - p.y
                    local along = dx * ux + dy * uy
                    if along > 0 and along < 300 and dx * dx + dy * dy < 90000 then
                        local f = Entity.GetRotation(c):GetForward()
                        local ahead = dx * f.x + dy * f.y
                        local gap = hull + math.max(8, NPC.GetHullRadius(c) or 16)
                        local side = math.abs(dx * f.y - dy * f.x)
                        if
                            ahead > gap * 0.55
                            and side < gap * 0.85
                            and f.x * ux + f.y * uy > 0.52
                            and (NPC.IsRunning(c) or (task.creep == c and ahead < gap + 30))
                        then
                            local cost = ahead + side * 1.4
                            if cost < score then
                                best, score = c, cost
                                task.clearance = ahead - math.sqrt(gap * gap - side * side)
                            end
                        end
                    end
                end
            end
            task.creep = best
            return best
        end
        local function steer(u, r, task, b, cursor)
            local h = pos(u)
            local dx, dy = cursor.x - h.x, cursor.y - h.y
            local range = math.sqrt(dx * dx + dy * dy)
            if range < 24 then
                if
                    r.last_order == "mcl_wave_step"
                    and free(u)
                    and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_wave_stop")
                then
                    r.last_order, r.destination = "mcl_wave_stop", nil
                end
                task.resume, task.creep, task.stride = nil, nil, nil
                return
            end
            local ux, uy = dx / range, dy / range
            local creep = blocker(h, ux, uy, u, b, task)
            local turned = task.x and task.x * ux + task.y * uy < 0.88
            task.x, task.y = ux, uy
            if task.resume then
                if creep and not turned and S.now < task.resume then return end
                task.resume = nil
            end
            local walking = NPC.IsRunning(u)
            if creep and not turned and walking and r.last_order ~= "mcl_wave_stop" then
                local speed = math.max(100, NPC.GetMoveSpeed(creep) or 325)
                local space = math.max(0, task.clearance)
                local stride = math.max(0.105, 0.19 - space / speed * 0.18)
                if not task.stride or S.now - task.stride >= stride then
                    if free(u) and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_wave_stop") then
                        task.resume = S.now + math.min(0.115, 0.045 + space / speed * 0.38)
                        task.stride, task.next_move = nil, nil
                        r.last_order, r.destination, r.until_at = "mcl_wave_stop", nil, S.now + 0.025
                    end
                    return
                end
            end
            if not turned and r.last_order == "mcl_wave_step" and task.next_move and S.now < task.next_move then
                return
            end
            local length = math.min(range, 360)
            local target = range <= 360 and cursor or Vector(h.x + ux * length, h.y + uy * length, h.z)
            if not safe(target, 800) then return end
            if
                not turned
                and walking
                and r.last_order == "mcl_wave_step"
                and r.destination
                and distance(h, r.destination) > 90
                and distance(target, r.destination) < 90
                and S.now < (r.repeat_at or 0)
            then
                return
            end
            if move(u, target, "mcl_wave_step") then
                if turned or not task.stride then task.stride = S.now end
                task.next_move = S.now + 0.09
            end
        end
        function Block.tick(blocked)
            if blocked or not ui.synergy:Get() or not ui.cb_sync:Get() or not native() then
                Block.cancel()
                return
            end
            S.cb = S.cb or { tasks = {}, ignore = {} }
            local b = S.cb
            if b.next_step and S.now < b.next_step then return end
            b.next_step = S.now + 0.027
            local cursor = Input.GetWorldCursorPos()
            if not cursor then
                Block.cancel()
                return
            end
            local tasks = {}
            for _, u in ipairs(S.units) do
                local r = record(u)
                if r and u ~= S.main and not absent(u) and not Unit.is_anchor(u) and not r.carry then
                    local id = index(u)
                    if
                        S.sel[id]
                        and not b.ignore[id]
                        and not Unit.is_saving(u, S.now)
                        and not manually_controlled(r)
                        and Unit.hp_pct(u) >= 45
                        and not (r.forecast and (r.forecast.soon or 0) > 30)
                        and safe(pos(u), 800)
                    then
                        if not b.scan or S.now >= b.scan then collect(b) end
                        local task = b.tasks[id]
                        if not task then
                            task = {}
                            S.farm_assign[id] = nil
                            r.stack, r.travel, r.wave_pos, r.farm_status, r.farm_rate = nil, nil, nil, nil, nil
                        end
                        tasks[id] = task
                        if not yielding(u) then steer(u, r, task, b, cursor) end
                    end
                end
            end
            for id in pairs(b.tasks) do
                if not tasks[id] then S.next_farm = S.now end
            end
            b.tasks = tasks
        end
    end

    local function farm_candidate(u, id, r, who)
        if S.cb and S.cb.tasks[id] then return false end
        if Unit.is_anchor(u) or r.carry or r.manual > S.now or manually_controlled(r) then return false end
        if not (who == 2 or (who == 0 and u ~= S.main) or (who == 1 and not S.sel[id])) then return false end
        if r.resume_farm and S.now < r.resume_farm then return false end
        if r.farm_danger and r.farm_danger > S.now then return false end
        if r.fight_until and r.fight_until > S.now then return false end
        if not absent(u) and enemy_at(pos(u), 1050) then
            r.fight_until = S.now + 2
            return false
        end
        if Orders.leave_spawn(u, r) or absent(u) then return false end
        if
            Unit.is_saving(u, S.now)
            and (
                not r.recover_hp
                or not S.fountain
                or r.save_until > S.now
                or r.recover_hold
                or r.save_landing
                or (S.fountain_recovery and S.fountain_recovery.unit == u)
            )
        then
            return false
        end
        return true
    end
    local stuns = {
        npc_dota_hero_lion = "lion_impale",
        npc_dota_hero_earthshaker = "earthshaker_fissure",
        npc_dota_hero_sven = "sven_storm_bolt",
        npc_dota_hero_vengefulspirit = "vengefulspirit_magic_missile",
        npc_dota_hero_skeleton_king = "skeleton_king_hellfire_blast",
        npc_dota_hero_chaos_knight = "chaos_knight_chaos_bolt",
    }
    local function enemy_has_stun(enemy)
        if not enemy then return false end
        local ability = stuns[NPC.GetUnitName(enemy)]
        if not ability then return false end
        local a = NPC.GetAbility(enemy, ability)
        return a and (Ability.GetCooldown(a) or 0) <= 0.1 and Ability.GetLevel(a) > 0
    end
    local function retreat(u, r)
        local p = pos(u)
        if not S.fountain then return false end
        local smart = ui.smart_farm:Get()
        local df, hp = distance(p, S.fountain), Unit.hp_pct(u)
        if r.recover_hp or hp <= (smart and ui.sf_hp:Get() or 24) then r.healing = true end
        if
            r.healing
            and not r.recover_hp
            and ((df < 1250 and hp >= 92 and Unit.mp_pct(u) >= 65) or (df >= 1250 and hp >= 85))
        then
            r.healing = nil
        end
        local enemy = enemy_at(p, smart and 1050 or 950)
        if not r.healing and not enemy and safe(p, smart and 850 or 700) then return false end
        if df <= 410 then return true end
        local has_stun = enemy and enemy_has_stun(enemy)
        if Rescue.can_save_poof(u) and (has_stun or hp < 40) then
            local dest, landing = retreat_destination(u, true)
            if
                dest
                and (not r.healing or distance(landing, S.fountain) < df - 300)
                and poof(u, dest, "mcl_farm_escape")
            then
                return true
            end
        end
        if enemy and not has_stun and net_at({ u }, enemy, pos(enemy), "mcl_farm_net", true) then return true end
        if r.healing and ui.save_tp:Get() and hp <= ui.save_poof_hp:Get() and not has_stun and tp_home(u) then
            return true
        end
        local home = S.fountain
        local can_escape = Rescue.can_save_poof(u) or (ui.save_tp:Get() and NPC.GetItemByIndex(u, 15))
        if enemy and distance(p, pos(enemy)) < 550 and not has_stun and can_escape then
            local trees = Trees.InRadius(p, 450, true)
            if trees and #trees >= 2 then
                local best, best_score = nil, -1
                local enemy_pos = pos(enemy)
                for _, tree in ipairs(trees) do
                    local tp = pos(tree)
                    local to_enemy = distance(tp, enemy_pos)
                    local to_me = distance(tp, p)
                    if to_me > 80 and to_me < 350 and to_enemy > 200 then
                        local score = to_enemy - to_me * 0.5
                        if score > best_score then
                            best, best_score = tp, score
                        end
                    end
                end
                if best then
                    local behind = offset(best, enemy_pos, -120)
                    if GridNav.IsTraversable(behind) and safe(behind, 200) then home = behind end
                end
            end
        elseif enemy and distance(p, pos(enemy)) < 550 then
            local away = offset(p, pos(enemy), -500)
            if safe(away, 400) then home = away end
        end
        move(u, home, "mcl_farm_retreat")
        return true
    end
    local function farm_mana_low(u)
        if not ui.farm_guard:Get() then return false end
        local a = NPC.GetAbility(u, K.POOF)
        if not a or Ability.GetLevel(a) < 1 then return false end
        return NPC.GetMana(u) < (Ability.GetManaCost(a) or 0)
    end
    local function farm_cover(u, point)
        for _, ally in ipairs(S.farm_allies or EMPTY) do
            if distance(point, ally) <= 800 then return true end
        end
        for _, other in ipairs(S.units) do
            if
                other ~= u
                and not absent(other)
                and distance(point, pos(other)) <= 800
                and not Unit.is_saving(other, S.now)
            then
                local a = NPC.GetAbility(other, K.POOF)
                if a and Ability.GetLevel(a) > 0 and NPC.GetMana(other) >= (Ability.GetManaCost(a) or 0) then
                    return true
                end
            end
        end
        return false
    end
    local function nearby_farm(u, here, point)
        return distance(here, point) <= 1100 and farm_cover(u, point) and safe(point, 1400)
    end
    local function farm_retreat_point(u, here, need_mana)
        local home = S.fountain
        if home and distance(here, home) <= 410 then return end
        local best, dist, stop_at = nil, math.huge, 550
        local anchor = S.anchor
        if anchor and anchor ~= u and not absent(anchor) then
            local r = record(anchor)
            local p = pos(anchor)
            local d = distance(here, p)
            if
                r
                and not r.carry
                and not Unit.is_saving(anchor, S.now)
                and Unit.hp_pct(anchor) >= 38
                and d < distance(here, home)
                and safe(p, 1400)
                and route_safe(here, p, nil, true)
            then
                if d <= 250 then return end
                if need_mana then return p end
                best, dist, stop_at = p, d, 250
            end
        end
        if need_mana and home and route_safe(here, home, nil, true) then return home end
        for _, tower in ipairs(S.own_towers) do
            local d = distance(here, tower)
            if
                d < dist
                and safe(tower, 1400)
                and route_safe(here, tower, nil, true)
                and (not need_mana or distance(tower, home) < distance(here, home) - 300)
            then
                best, dist, stop_at = tower, d, 550
            end
        end
        if best and dist <= stop_at then return end
        if best then return best end
        if home and route_safe(here, home, nil, true) then return home end
    end
    function Farm.closing_speed(here, entry)
        if not entry.previous then return 0 end
        local dt = entry.at - entry.previous_at
        if dt < 0.06 or dt > 0.21 then return 0 end
        local gain = distance(here, entry.previous) - distance(here, entry.pos)
        return math.max(0, math.min(650, gain / dt))
    end

    function Farm.escape_projection(u, hp, forecast)
        local rate = recent_health_loss(u, hp)
        local incoming = forecast and forecast.soon or 0
        local window = math.min(1.6, poof_time(NPC.GetAbility(u, K.POOF)) + 0.15)
        local after = hp - math.max(incoming, rate * window)
        local critical = hp <= ui.save_dig_hp:Get() or incoming >= hp or (rate >= 15 and after <= 5)
        return critical, after <= ui.save_poof_hp:Get()
    end
    function Farm.guard_worker(u, r)
        local id = index(u)
        if u == S.main or not alive(u) or Unit.is_anchor(u) or r.carry or r.manual > S.now
            or manually_controlled(r) or (r.external_until or 0) > S.now
            or (ui.farm_who:Get() == 1 and S.sel[id]) or (S.cb and S.cb.tasks[id]) then
            Farm.release_guard(r)
            return
        end
        if absent(u) or not S.fountain or S.now < (r.farm_check or -math.huge) then return end
        local here = pos(u)
        if distance(here, S.fountain) < 750 then
            Farm.release_guard(r)
            return
        end
        local approaching = false
        local count, nearest, gap = 0, nil, math.huge
        for _, entry in ipairs(S.enemies) do
            local enemy = entry.u
            if alive(enemy) and not Entity.IsDormant(enemy) and NPC.IsVisible(enemy) and not NPC.IsIllusion(enemy) then
                local d = distance(here, entry.pos)
                if d <= 1600 then
                    local closing = Farm.closing_speed(here, entry)
                    if closing >= 180 and d - closing * 1.4 <= 850 then approaching = true end
                    count = count + 1
                    if d < gap then nearest, gap = enemy, d end
                end
            end
        end
        local attacked = r.farm_hit and S.now - r.farm_hit < 2.5
        local group = count >= 2
        if not group and not approaching and gap > 1050 and not attacked then return end
        if (group or gap < 750) and S.now >= (r.ambush_after or -math.huge) then
            Farm.mark_ambush(here)
            r.ambush_after = S.now + 5
        end
        r.farm_danger = math.max(r.farm_danger or 0, S.now + 3)
        r.stack, r.travel, r.wave_pos, S.farm_assign[id] = nil, nil, nil, nil
        if not free(u) or Unit.is_saving(u, S.now) then return end
        r.farm_check = S.now + 0.12
        local hp = Unit.hp_pct(u)
        local critical, early = Farm.escape_projection(u, hp, r.forecast)
        if critical and Rescue.save_actions.dig.use(u) then
            r.resume_farm = S.now + 6
            return
        end
        if (group or approaching or early or attacked or gap <= 700 or (nearest and enemy_has_stun(nearest)))
            and Rescue.can_save_poof(u) then
            local dest = retreat_destination(u, true, group and 1600 or 1100)
            if dest and poof(u, dest, "mcl_farm_escape") then
                Farm.mark_ambush(here)
                r.resume_farm = S.now + 6
                r.farm_hit = nil
                return
            end
        end
        if gap > 1050 and early and tp_home(u) then
            Farm.mark_ambush(here)
            r.resume_farm = S.now + 6
            return
        end
        if nearest and gap <= 750 and targetable(nearest)
            and net_at({u}, nearest, pos(nearest), "mcl_farm_net", true) then return end
        local goal = farm_retreat_point(u, here, false) or S.fountain
        if nearest then
            local danger = pos(nearest)
            local step = offset(here, goal, math.min(500, distance(here, goal)))
            if distance(step, danger) < gap then
                local away = offset(here, danger, -550)
                if GridNav.IsTraversable(away) and distance(away, S.enemy_fountain) > 2450 then
                    local better = true
                    for _, tower in ipairs(S.enemy_towers) do
                        if distance(away, tower) < 975 then better = false break end
                    end
                    for _, entry in ipairs(S.enemies) do
                        if distance(away, entry.pos) < gap then better = false break end
                    end
                    if better then goal = away end
                end
            end
        end
        if distance(here, goal) > 900 then
            local step = offset(here, goal, 850)
            if GridNav.IsTraversable(step) then goal = step end
        end
        move(u, goal, "mcl_farm_retreat")
    end

    function Farm.protect_workers(held)
        if not ui.farm_enable:Get() or not ui.farm_rescue:Get() then return end
        if held or ui.combo_key:IsDown() then
            Farm.reset_guard()
            return
        end
        for _, u in ipairs(S.units) do
            local r = record(u)
            if r and r.auto_farm then Farm.guard_worker(u, r) end
        end
    end
    function Farm.occupied_goals(workers)
        local claims = {}
        for _, u in ipairs(workers) do
            local r = record(u)
            if r and r.auto_farm and not free(u) then
                claims[index(u)] = r.wave_pos or pos(u)
            end
        end
        return claims
    end
    local function available_farm_poof(u)
        if Farm.reserve_poof(pos(u)) then return end
        local a = NPC.GetAbility(u, K.POOF)
        if not castable(u, a) or Ability.GetAltCastState(a) or state(u, M.MODIFIER_STATE_ROOTED) then return end
        local cost = Ability.GetManaCost(a) or 0
        local keep = math.max(ui.farm_keep_poofs:Get(), ui.farm_guard:Get() and 1 or 0)
        local reserve = math.max(NPC.GetMaxMana(u) * ui.farm_mana:Get() / 100, cost * keep)
        if NPC.GetMana(u) - cost >= reserve then return a end
    end
    local function farm_poof(u, creeps)
        local a = ui.farm_poof:Get() and available_farm_poof(u)
        if not a then return false end
        local n, hp, rad, here = 0, 0, special(a, "radius"), pos(u)
        for _, creep in ipairs(creeps) do
            if targetable(creep) and distance(here, pos(creep)) <= rad - 10 then
                n, hp = n + 1, hp + Entity.GetHealth(creep)
            end
        end
        return n >= 2 and (n >= 3 or hp > poof_damage(a) * 2) and poof(u, u, "mcl_farm_poof")
    end
    local function exit_point(c, info, from)
        if not S.fountain then return nil end
        local direction = math.atan(S.fountain.y - c.pos.y, S.fountain.x - c.pos.x)
        local length = 640
        if c.box then length = math.max(length, distance(c.box.min, c.box.max) * 0.5 + 230) end
        if info then
            local radius = c.box and distance(c.box.min, c.box.max) * 0.5 or 290
            for _, neutral in ipairs(info.creeps) do
                if alive(neutral) and NPC.IsRanged(neutral) then
                    length = math.max(length, radius + NPC.GetAttackRange(neutral) + NPC.GetHullRadius(neutral) + 120)
                end
            end
        end
        for _, angle in ipairs({ 0, 0.65, -0.65, 1.3, -1.3, math.pi }) do
            local p = Vector(
                c.pos.x + math.cos(direction + angle) * length,
                c.pos.y + math.sin(direction + angle) * length,
                c.pos.z
            )
            if not in_box(p, c, 55) and route_safe(from or c.pos, p) then return p end
        end
    end
    local function is_weak_farmer(u)
        local dmg = (NPC.GetTrueDamage(u) + NPC.GetTrueMaximumDamage(u)) * 0.5
        return dmg < 80 or NPC.GetCurrentLevel(u) < 8
    end
    local function can_share(u, c, info, counts)
        local assigned = counts[c.id] or 0
        if S.farm_assign[index(u)] == c.id then assigned = math.max(0, assigned - 1) end
        local weak = is_weak_farmer(u)
        local capacity = 1
        if info then
            if info.gold >= 240 or info.count >= 5 or (info.is_ancient and info.total_hp >= 3000) then
                capacity = 2
            elseif weak and info.total_hp >= 800 then
                capacity = 2
            end
        elseif weak then
            capacity = 2
        end
        if assigned >= capacity then return false end
        return not (
            (c.ancient or (info and info.is_ancient))
            and (not ui.farm_ancients:Get() or (assigned == 0 and (NPC.GetCurrentLevel(u) < 10 or Unit.hp_pct(u) < 50)))
        )
    end
    local function farmer_stats(u)
        local damage = (NPC.GetTrueDamage(u) + NPC.GetTrueMaximumDamage(u)) * 0.5
        local stats = {
            dps = math.max(1, damage * NPC.GetAttacksPerSecond(u)),
            speed = math.max(1, NPC.GetMoveSpeed(u)),
            range = NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u),
            windup = math.max(0.1, NPC.GetAttackAnimPoint(u) or 0.4),
        }
        local a = ui.farm_poof:Get() and available_farm_poof(u)
        if a then
            stats.burst, stats.cast_time = 2 * poof_damage(a), poof_time(a)
        end
        return stats
    end
    local function clear_time(info, stats, workers)
        local hp = info.attack_hp
        local seconds = hp / stats.dps
        if stats.burst and info.count >= 2 then
            local saved_hp = math.min(hp, stats.burst * info.poof_factor)
            seconds = math.min(seconds, stats.cast_time + (hp - saved_hp) / stats.dps)
        end
        return math.max(stats.windup, seconds / workers) + 0.25 * info.count
    end
    local function distance_to_edge(p, to, c, pad)
        if not in_box(p, c, pad) then return 0 end
        local len = distance(p, to)
        if len < 1 then return 0 end
        local dx, dy = (to.x - p.x) / len, (to.y - p.y) / len
        if not c.box then
            local ox, oy = p.x - c.pos.x, p.y - c.pos.y
            local dot = ox * dx + oy * dy
            return math.max(0, -dot + math.sqrt(math.max(0, dot * dot + (290 + pad) ^ 2 - ox * ox - oy * oy)))
        end
        local function axis(v, d, lo, hi)
            if d > 0.001 then return (hi + pad - v) / d end
            if d < -0.001 then return (lo - pad - v) / d end
            return math.huge
        end
        return math.min(axis(p.x, dx, c.box.min.x, c.box.max.x), axis(p.y, dy, c.box.min.y, c.box.max.y))
    end
    local function stack_timing(u, c, info, stats, creep, point)
        local h, p = pos(u), pos(creep)
        local approach = math.max(0, distance(h, p) - stats.range - NPC.GetHullRadius(creep)) / stats.speed
        local hit = approach + (NPC.GetTimeToFace(u, creep) or 0) + stats.windup + 0.12
        local run = distance_to_edge(p, point, c, NPC.GetHullRadius(u) + 60) / stats.speed
            + (NPC.GetTimeToFacePosition(u, point) or 0)
        for _, neutral in ipairs(info.creeps) do
            if alive(neutral) then
                local edge = distance_to_edge(pos(neutral), point, c, NPC.GetHullRadius(neutral) + 60)
                local speed = math.max(1, math.min(stats.speed, NPC.GetMoveSpeed(neutral)))
                local chase = edge / speed + (NPC.GetTimeToFacePosition(neutral, point) or 0)
                if NPC.IsAttacking(neutral) then chase = chase + (NPC.GetAttackAnimPoint(neutral) or 0) end
                if NPC.IsRanged(neutral) and edge > 0 then chase = chase + NPC.GetAttackRange(neutral) / stats.speed end
                run = math.max(run, chase)
            end
        end
        return 60 - hit - run - 1.0, hit
    end
    local scouting_estimate = { gold = 90, attack_hp = 1500, count = 3, poof_factor = 2 }
    local function farm_target(creep)
        local ok = S.farm_targets[creep]
        if ok ~= nil then return ok end
        ok = targetable(creep) and Entity.GetTeamNum(creep) ~= Entity.GetTeamNum(S.main)
        if ok then
            if ui.wg:Get() then
                ok = Windguild.attackable(creep)
            else
                ok = not state(creep, M.MODIFIER_STATE_ATTACK_IMMUNE)
            end
        end
        S.farm_targets[creep] = ok
        return ok
    end
    function Farm.xp_share(dota_time)
        local early = dota_time < 900
        local gold = (early and ui.farm_gold_early or ui.farm_gold_late):Get()
        local xp = (early and ui.farm_xp_early or ui.farm_xp_late):Get()
        return xp / math.max(gold + xp, 1)
    end
    function Farm.reward(gold, xp, share)
        if not xp or share == 0 then return gold end
        return gold + (xp - gold) * share
    end
    function Farm.path_clear(here, point)
        if #S.ambushes == 0 or distance(here, point) < 400 then return true end
        local dx, dy = point.x - here.x, point.y - here.y
        local len = dx * dx + dy * dy
        local close = false
        for _, zone in ipairs(S.ambushes) do
            if segment_distance_sq(zone.pos, here, dx, dy, len) < 2100 * 2100 then
                close = true
                break
            end
        end
        if not close then return true end
        local path = GridNav.BuildPath(here, point, false)
        if not path or #path == 0 then return false end
        local from = here
        for _, step in ipairs(path) do
            if Farm.crosses_ambush(from, step, true) then return false end
            from = step
        end
        return not Farm.crosses_ambush(from, point)
    end
    local function best_task(u, counts, pulls, dota_time, here, id, r, low_mana)
        local sec, stats = dota_time % 60, farmer_stats(u)
        local smart = ui.smart_farm:Get()
        local share = smart and Farm.xp_share(dota_time) or 0
        local penalty = smart and ui.risk_weight:Get() * 0.0001 or 0
        local best, kind, score, plan, rate, victim = nil, nil, -math.huge, nil, nil, nil
        local committed_id = r.commit_until and S.now < r.commit_until and S.farm_assign[id]
        local keep_camp = false
        if dota_time >= 55 then
            local allow_enemy = ui.farm_enemy_jg:Get()
            local can_stack = not low_mana
                and sec >= 45
                and ui.farm_stack:Get()
                and Unit.hp_pct(u) >= 40
                and Unit.mp_pct(u) >= 30
            for _, c in ipairs(S.camps) do
                if
                    not S.farm_disabled_camps[c.id]
                    and (S.farm_cleared[c.id] or -math.huge) <= S.now
                    and not (r.avoid_id == c.id and S.now < r.avoid_until)
                then
                    local info = S.camp_intel[c.id]
                    if c.enemy_side == nil and S.enemy_fountain and S.fountain then
                        c.enemy_side = distance(c.pos, S.enemy_fountain) < distance(c.pos, S.fountain)
                    end
                    local close_enough = not low_mana
                        or (
                            info
                            and #info.creeps > 0
                            and not c.enemy_side
                            and not c.ancient
                            and not info.is_ancient
                            and nearby_farm(u, here, c.pos)
                        )
                    if
                        close_enough
                        and not pulls[c.id]
                        and (not c.enemy_side or allow_enemy)
                        and can_share(u, c, info, counts)
                        and not (r.blocked_goal and S.now < r.blocked_until and distance(c.pos, r.blocked_goal) < 450)
                        and not Farm.crowded(id, c.pos, c.risk)
                        and route_safe(here, c.pos, c)
                    then
                        local sample = S.camp_samples[c.id]
                        if sample and sample.tier ~= c.tier then sample = nil end
                        local pack = sample or S.tier_samples[c.tier] or scouting_estimate
                        local creeps = info or pack
                        local gold = info and info.known and info.gold or pack.gold
                        local workers = math.max(1, 1 + (counts[c.id] or 0) - (S.farm_assign[id] == c.id and 1 or 0))
                        local creep = info and find_nearest(here, info.creeps, farm_target)
                        local travel = math.max(0, distance(here, creep and pos(creep) or c.pos) - stats.range)
                            / stats.speed
                        local clear = clear_time(creeps, stats, workers)
                        local weight = S.farm_assign[id] == c.id and 1.12 or 1
                        if smart then weight = weight * Farm.weight(c.risk, penalty) end
                        if not creep then
                            weight = weight * (info and 0.78 or 0.58)
                            if c.team_clear then
                                if travel < 60 - sec then weight = weight * 0.15 end
                            elseif c.extra_stacks > 0 then
                                weight = weight * (1 + 0.12 * math.min(c.extra_stacks, 3))
                            end
                        end
                        if c.enemy_side then weight = weight / (1 + 0.24 * S.missing) end
                        local per_minute = 60 / (workers * (travel + clear))
                        local gpm = gold * per_minute
                        local reward = Farm.reward(gold, creeps.xp, share)
                        local value = weight * reward * per_minute
                        if is_weak_farmer(u) and workers == 1 then
                            value = value * 0.7
                        elseif is_weak_farmer(u) and workers >= 2 then
                            value = value * 1.15
                        end
                        local candidate
                        if
                            creep
                            and can_stack
                            and travel < 3
                            and travel + clear + 1 > 60 - sec
                            and not S.stack_watch[c.id]
                        then
                            local point = exit_point(c, info)
                            if point then
                                local start = stack_timing(u, c, info, stats, creep, point)
                                if sec <= start + 0.35 and start - sec <= 6 then
                                    local return_time = distance(point, c.pos) / stats.speed
                                    local stack_value = weight
                                        * 60
                                        * math.min(Farm.reward(pack.gold, pack.xp, share), reward)
                                        / (workers * (60 - sec + return_time + 0.5))
                                        * 0.8
                                    if stack_value > value then
                                        value = stack_value
                                        candidate =
                                            { cid = c.id, camp = c, point = point, creep = creep, second = start }
                                    end
                                end
                            end
                        end
                        local keep = committed_id == c.id and not c.team_clear
                        if
                            (keep or (not keep_camp and value > score))
                            and (not info or #info.creeps == 0 or (creep and route_safe(here, pos(creep))))
                            and (not low_mana or (creep and nearby_farm(u, here, pos(creep))))
                        then
                            keep_camp = keep
                            best, kind, score, plan, victim = c, "camp", value, candidate, creep
                            rate = (smart or (creep and info.known)) and gpm or nil
                        end
                    end
                end
            end
        end
        local prefer_wave = kind == "camp"
            and distance(here, best.pos) > 2200
            and Unit.hp_pct(u) < ui.farm_wave_hp:Get()
        local enemies_bottom = 0
        for _, e in ipairs(S.enemies) do
            if e.pos and e.pos.y < 0 then enemies_bottom = enemies_bottom + 1 end
        end
        local top_safe = enemies_bottom >= 3
        local function wave_threatens_tower(w)
            if not S.own_towers or #S.own_towers == 0 then return false end
            for _, tower in ipairs(S.own_towers) do
                if distance(w.pos, tower) < 900 then
                    local allies_near = 0
                    for _, ally in ipairs(S.units) do
                        if ally ~= u and distance(pos(ally), tower) < 700 then allies_near = allies_near + 1 end
                    end
                    local enemies_near = enemy_at(w.pos, 800)
                    if allies_near == 0 and not enemies_near then return true end
                end
            end
            return false
        end
        for _, w in ipairs(S.waves) do
            if
                ui.farm_waves:Get()
                and #w.creeps >= 2
                and (not smart or not w.owner or w.owner == id)
                and not (r.blocked_goal and S.now < r.blocked_until and distance(w.pos, r.blocked_goal) < 450)
                and not Farm.crowded(id, w.pos, w.risk)
                and (not low_mana or nearby_farm(u, here, w.pos))
            then
                local travel = math.max(0, distance(here, w.pos) - stats.range) / stats.speed
                local gold = (w.low + w.high) / 2
                local per_minute = 60 / (travel + clear_time(w, stats, 1))
                local gpm = gold * per_minute
                local value = smart and Farm.reward(gold, w.xp, share) * per_minute * Farm.weight(w.risk, penalty)
                    or gpm
                if top_safe and w.pos.y > 0 then value = value * 1.25 end
                if smart and gold > 140 and (w.risk or 100) < 30 then value = value * 1.15 end
                if wave_threatens_tower(w) then value = value * 1.4 end
                if smart and r.wave_pos and distance(r.wave_pos, w.pos) < 570 then value = value * 1.12 end
                if
                    (
                        value > score
                        or (prefer_wave and kind == "camp" and distance(here, w.pos) < distance(here, best.pos))
                    ) and route_safe(here, w.pos)
                then
                    local creep = find_nearest(here, w.creeps, farm_target)
                    if
                        creep
                        and route_safe(here, pos(creep))
                        and (not low_mana or nearby_farm(u, here, pos(creep)))
                    then
                        best, kind, score, plan, rate, victim = w, "wave", value, nil, smart and gpm or nil, creep
                    end
                end
            end
        end
        return best, kind, plan, rate, victim
    end
    local function set_assignment(u, cid, counts)
        local id = index(u)
        local r = record(u)
        local old = S.farm_assign[id]
        if old == cid then return end
        if old then counts[old] = math.max(0, (counts[old] or 1) - 1) end
        if cid then counts[cid] = (counts[cid] or 0) + 1 end
        S.farm_assign[id] = cid
        r.travel = nil
        r.commit_until = S.now + 3.5
    end
    local function stalled_at_camp(u, c, creep)
        local r, p = record(u), pos(u)
        if
            creep
            and (
                NPC.IsAttacking(u)
                or distance(p, pos(creep))
                    <= NPC.GetAttackRange(u) + NPC.GetAttackRangeBonus(u) + NPC.GetHullRadius(creep)
            )
        then
            r.travel = nil
        elseif not r.travel or r.travel.cid ~= c.id or distance(p, r.travel.pos) > 100 then
            r.travel = { pos = p, at = S.now, cid = c.id }
        elseif S.now - r.travel.at > 4.5 then
            r.avoid_id, r.avoid_until, r.travel = c.id, S.now + 12, nil
            return true
        end
        return false
    end
    local function release_stack(r, pulls)
        if r.stack and pulls[r.stack.cid] == r.stack then pulls[r.stack.cid] = nil end
        r.stack = nil
    end
    local function run_stack(u, r, pulls, t)
        local plan = r.stack
        if
            not ui.farm_stack:Get()
            or S.farm_disabled_camps[plan.cid]
            or t >= plan.spawn + 0.65
            or state(u, M.MODIFIER_STATE_ROOTED)
            or (not plan.pull_at and state(u, M.MODIFIER_STATE_DISARMED))
            or not route_safe(pos(u), plan.point)
        then
            release_stack(r, pulls)
            return false
        end
        if plan.pull_at then
            if S.now >= plan.pull_at and distance(pos(u), plan.point) > 60 then
                move(u, plan.point, "mcl_stack_pull")
            end
            return true
        end
        local info = S.camp_intel[plan.cid]
        if not info or not farm_target(plan.creep) or t >= plan.spawn or not route_safe(pos(u), pos(plan.creep)) then
            release_stack(r, pulls)
            return false
        end
        local stats = farmer_stats(u)
        local start, hit = stack_timing(u, plan.camp, info, stats, plan.creep, plan.point)
        local delay = plan.spawn - 60 + start - t
        if delay < -0.65 then
            release_stack(r, pulls)
            return false
        end
        plan.second = start
        if delay > 0.15 then
            if not plan.stage then
                local p = pos(plan.creep)
                local length =
                    math.min(distance(p, plan.point), math.max(350, distance_to_edge(p, plan.point, plan.camp, 70)))
                plan.stage = offset(p, plan.point, length)
            end
            if not route_safe(pos(u), plan.stage) then
                release_stack(r, pulls)
                return false
            end
            if distance(pos(u), plan.stage) > 60 then
                move(u, plan.stage, "mcl_stack_stage")
            elseif
                r.last_order ~= "mcl_stack_wait"
                and issue(u, order.DOTA_UNIT_ORDER_HOLD_POSITION, nil, nil, nil, "mcl_stack_wait")
            then
                r.last_order = "mcl_stack_wait"
            end
            return true
        end
        if attack(u, plan.creep, "mcl_stack_aggro") then
            plan.pull_at = S.now + hit
            local watch = { camp = plan.camp, spawn = plan.spawn, old = {}, born = {} }
            for _, neutral in ipairs(info.creeps) do
                watch.old[neutral] = true
            end
            S.stack_watch[plan.cid] = watch
        end
        return true
    end
    local function pickup_rune(u, r, h)
        if not ui.farm_runes:Get() or state(u, M.MODIFIER_STATE_ROOTED) then return false end
        local best, dist = nil, 600
        for _, rune in ipairs(S.runes) do
            local claim = Entity.IsEntity(rune) and S.rune_claims[index(rune)]
            if claim and not Entity.IsDormant(rune) and Rune.GetRuneType(rune) ~= Enum.RuneType.DOTA_RUNE_INVALID then
                local p = pos(rune)
                local d = distance(h, p)
                if d < 600 and claim.owner == u and S.now < claim.retry and route_safe(h, p) then return true end
                if
                    d < dist
                    and S.now >= (claim.retry or -math.huge)
                    and S.now >= (claim.skip or -math.huge)
                    and route_safe(h, p)
                then
                    best, dist = rune, d
                end
            end
        end
        if not best or not issue(u, order.DOTA_UNIT_ORDER_PICKUP_RUNE, best, nil, nil, "mcl_rune") then return false end
        local claim = S.rune_claims[index(best)]
        claim.owner, claim.retry, claim.tries = u, S.now + 0.9, claim.tries + 1
        if claim.tries >= 3 then
            claim.tries, claim.skip = 0, S.now + 12
        end
        r.last_order, r.destination, r.until_at = "mcl_rune", pos(best), S.now + 0.18
        return true
    end
    local function unblock_camp(u, r, h, c, t)
        if move(u, exit_point(c, nil, h), "mcl_unblock") then
            r.unblock_until = t - t % 60 + 60.4
            r.travel = nil
        end
    end
    local function hold_farm(u, r, receiving)
        if issue(u, order.DOTA_UNIT_ORDER_HOLD_POSITION, nil, nil, nil, "mcl_farm_hold") then
            r.last_order, r.travel = nil, nil
            if receiving then r.unblock_until = nil else r.until_at = S.now + 0.14 end
        end
    end
    local function stop_farm_order(u, r, receiving)
        local tag = r.last_order
        if
            (not receiving and (tag == "mcl_mana_retreat" or tag == "mcl_gank_retreat" or tag == "mcl_farm_retreat"))
            or (receiving and tag == "mcl_unblock")
            or tag == "mcl_farm_travel"
            or tag == "mcl_camp"
            or tag == "mcl_wave"
            or tag == "mcl_rune"
            or tag == "mcl_stack_stage"
            or tag == "mcl_stack_partner"
            or tag == "mcl_stack_pull"
            or tag == "mcl_stack_aggro"
        then
            hold_farm(u, r, receiving)
        end
    end
    Farm.stop_anchor_order = stop_farm_order
    local function release_worker(u, r)
        stop_farm_order(u, r)
        r.stack, r.commit_until = nil, nil
        r.farm_rate, r.farm_status, r.farm_gold, r.wave_pos = nil, nil, nil, nil
        r.travel, r.unblock_until = nil, nil
    end

    function Farm.stop()
        if not S.farming then return end
        for _, u in ipairs(S.units) do
            local r = record(u)
            if r then
                release_worker(u, r)
                r.healing = nil
            end
        end
        S.farming, S.farm_assign, S.stack_watch = nil, {}, {}
        S.farm_targets, S.rune_claims, S.runes = nil, nil, {}
    end

    function Rescue.hold_receivers()
        for _, u in ipairs(S.units) do
            local r = record(u)
            if r and r.last_order and (r.incoming_until or -math.huge) > S.now
                and r.manual <= S.now and not manually_controlled(r) and (r.external_until or -math.huge) <= S.now
                and not r.carry and not r.escape_cast and not r.combat_poof and not r.precast
                and not r.healing and not Unit.is_saving(u, S.now) and not absent(u) and free(u)
                and safe(pos(u), 900) and not Farm.gank_near(pos(u)) then
                Combat.stop_chase(u, true)
                if r.last_order then stop_farm_order(u, r, true) end
            end
        end
    end

    local function farm_worker(u, counts, pulls, dota_time)
        if not free(u) then return end
        local id, r, h = index(u), record(u), pos(u)
        if r.wave_pos then
            for _, w in ipairs(S.waves) do
                if w.owner == id then w.owner = nil end
            end
        end
        r.farm_rate, r.farm_status, r.farm_gold = nil, nil, nil
        if retreat(u, r) then
            r.farm_status = r.healing and "mc_farm_heal" or "mc_farm_flee"
            release_stack(r, pulls)
            set_assignment(u, nil, counts)
            return
        end
        local sec = dota_time % 60
        local low_mana = farm_mana_low(u)
        local gank = Farm.gank_near(h)
        if not gank and (r.incoming_until or -math.huge) > S.now then
            release_stack(r, pulls)
            set_assignment(u, nil, counts)
            r.wave_pos = nil
            return
        end
        if gank or (low_mana and (not farm_cover(u, h) or distance(h, S.fountain) <= 410)) then
            release_stack(r, pulls)
            set_assignment(u, nil, counts)
            r.wave_pos, r.unblock_until = nil, nil
            r.farm_status = low_mana and "mc_farm_low_mp" or "mc_farm_flee"
            local goal = farm_retreat_point(u, h, low_mana)
            if not goal and S.fountain and distance(h, S.fountain) > 410 then goal = S.fountain end
            if goal then
                move(u, goal, low_mana and "mcl_mana_retreat" or "mcl_gank_retreat")
            else
                stop_farm_order(u, r)
            end
            return
        end
        if low_mana and r.stack then release_stack(r, pulls) end
        if r.stack and run_stack(u, r, pulls, dota_time) then return end
        if r.unblock_until and dota_time < r.unblock_until and r.last_order == "mcl_unblock" then
            if not route_safe(h, r.destination) then hold_farm(u, r) end
            return
        end
        for _, c in ipairs(S.camps) do
            local pull = pulls[c.id]
            if
                not low_mana
                and pull
                and (S.farm_assign[id] == c.id or in_box(h, c, 80))
                and route_safe(h, pull.point)
            then
                if distance(h, pull.point) > 60 then move(u, pull.point, "mcl_stack_partner") end
                return
            end
            if dota_time >= 55 and sec >= 57.4 and in_box(h, c, 20) then
                unblock_camp(u, r, h, c, dota_time)
                return
            end
        end
        if
            ui.farm_travel:Get() and
            ui.farm_poof_out:Get()
            and distance(h, S.fountain) < 1100
            and Unit.hp_pct(u) >= 92
            and Unit.mp_pct(u) >= 65
            and available_farm_poof(u)
        then
            local dest, score
            for _, other in ipairs(S.units) do
                if
                    other ~= u
                    and not absent(other)
                    and not Unit.is_anchor(other)
                    and not record(other).carry
                    and not Unit.is_saving(other, S.now)
                then
                    local landing = Rescue.poof_landing(u, other)
                    if
                        landing and not Farm.gank_near(landing)
                        and not Farm.reserve_poof(landing) and not Farm.unsafe_area(landing)
                        and safe(landing, 1100)
                        and distance(landing, S.fountain) > 1800
                        and (
                            ui.farm_enemy_jg:Get()
                            or distance(landing, S.enemy_fountain) >= distance(landing, S.fountain)
                        )
                    then
                        local val = S.farm_assign[index(other)] and 2 or 1
                        if not dest or val > score then
                            dest, score = other, val
                        end
                    end
                end
            end
            if dest and poof(u, dest, "mcl_leave_fountain") then return end
        end
        if not low_mana and pickup_rune(u, r, h) then
            set_assignment(u, nil, counts)
            return
        end
        local old = S.farm_assign[id]
        local target, kind, plan, rate, creep = best_task(u, counts, pulls, dota_time, h, id, r, low_mana)
        if target and not Farm.path_clear(h, creep and pos(creep) or target.pos) then
            r.blocked_goal, r.blocked_until = target.pos, S.now + 3
            target, kind, plan, rate, creep = best_task(u, counts, pulls, dota_time, h, id, r, low_mana)
            if target and not Farm.path_clear(h, creep and pos(creep) or target.pos) then
                set_assignment(u, nil, counts)
                stop_farm_order(u, r)
                return
            end
            if not target then stop_farm_order(u, r) end
        end
        if target then S.farm_claims[id] = target.pos end
        r.farm_rate = rate
        set_assignment(u, kind == "camp" and target.id or nil, counts)
        if not target then
            if low_mana then
                r.farm_status = "mc_farm_low_mp"
                stop_farm_order(u, r)
                return
            end
            if r.last_order == "mcl_mana_retreat" or r.last_order == "mcl_gank_retreat" then hold_farm(u, r) end
            r.farm_status = "mc_farm_wait"
            local travel = r.last_order == "mcl_farm_travel"
                or r.last_order == "mcl_rune"
                or r.last_order == "mcl_stack_stage"
                or r.last_order == "mcl_stack_pull"
                or r.last_order == "mcl_stack_partner"
            local attacking = r.last_order == "mcl_camp"
                or r.last_order == "mcl_wave"
                or r.last_order == "mcl_stack_aggro"
            local goal = travel and r.destination or (attacking and targetable(r.last_target) and pos(r.last_target))
            local cancelled_camp = old and (r.last_order == "mcl_farm_travel" or r.last_order == "mcl_camp")
            if
                (travel or attacking)
                and (
                    not goal
                    or cancelled_camp
                    or S.farm_disabled_camps[old]
                    or r.last_order == "mcl_rune"
                    or (r.last_order == "mcl_wave" and not ui.farm_waves:Get())
                    or not route_safe(h, goal)
                )
            then
                hold_farm(u, r)
            end
            return
        end
        if kind == "wave" then
            r.farm_status = "mc_farm_wave_gold"
            r.farm_gold = target and target.low and math.floor((target.low + target.high) / 2) or nil
        else
            r.farm_status = "mc_farm_camp_gold"
            local info = target and S.camp_intel[target.id]
            r.farm_gold = info and info.known and math.floor((info.low + info.high) / 2) or nil
        end
        if low_mana then
            r.farm_status, r.farm_gold = "mc_farm_low_mp", nil
        end
        if
            kind == "camp"
            and not plan
            and ui.farm_travel:Get()
            and distance(h, target.pos) > 2200
            and available_farm_poof(u)
        then
            local best, best_d = nil, distance(h, target.pos) - 400
            for _, other in ipairs(S.units) do
                if
                    other ~= u
                    and not absent(other)
                    and not Unit.is_anchor(other)
                    and not Unit.is_saving(other, S.now)
                then
                    local point = Rescue.poof_landing(u, other)
                    local d = point and distance(point, target.pos)
                    if
                        d
                        and d < best_d
                        and not Farm.gank_near(point)
                        and safe(point, 1050)
                        and not Farm.reserve_poof(point) and not Farm.unsafe_area(point)
                        and route_safe(point, target.pos, target)
                    then
                        best, best_d = other, d
                    end
                end
            end
            if best and poof(u, best, "mcl_farm_travel_poof") then return end
        end
        if plan then
            plan.spawn = dota_time - sec + 60
            r.stack, pulls[plan.cid], r.travel = plan, plan, nil
            if run_stack(u, r, pulls, dota_time) then return end
        end
        if kind == "wave" then
            if ui.smart_farm:Get() then
                target.owner, r.wave_pos = id, target.pos
            else
                r.wave_pos = nil
            end
            if not farm_poof(u, target.creeps) then attack(u, creep, "mcl_wave") end
            return
        end
        local c, info = target, S.camp_intel[target.id]
        if stalled_at_camp(u, c, creep) then
            r.farm_status, r.farm_rate, r.farm_gold = "mc_farm_wait", nil, nil
            set_assignment(u, nil, counts)
            if r.last_order == "mcl_farm_travel" or r.last_order == "mcl_camp" then hold_farm(u, r) end
            return
        end
        if creep then
            if not farm_poof(u, info.creeps) then attack(u, creep, "mcl_camp") end
        elseif dota_time >= 55 and sec >= 56 and in_box(h, c, 50) then
            unblock_camp(u, r, h, c, dota_time)
        elseif distance(h, c.pos) < 230 and math.abs(h.z - c.pos.z) < 160 and FogOfWar.IsPointVisible(c.pos) then
            local since = S.farm_empty_seen[c.id]
            if not since or S.now - since > 1 then
                S.farm_empty_seen[c.id] = S.now
            elseif S.now - since >= 0.45 then
                S.farm_cleared[c.id] = S.now + 61 - sec
                S.farm_empty_seen[c.id] = nil
                set_assignment(u, nil, counts)
            end
        else
            move(u, c.pos, "mcl_farm_travel")
        end
    end
    function Farm.run()
        if not ui.farm_enable:Get() then return Farm.stop() end
        S.farming = true
        if S.now < S.next_farm then return end
        Farm.update_risks()
        for _, w in ipairs(S.waves) do
            w.owner = nil
        end
        S.next_farm = S.now + 0.25
        S.farm_targets = {}
        local counts, workers, pulls = {}, {}, {}
        local who = ui.farm_who:Get()
        local dota_time = GameRules.GetDOTATime(false, false)
        for _, u in ipairs(S.units) do
            local r = record(u)
            if r then
                local id = index(u)
                if farm_candidate(u, id, r, who) then
                    workers[#workers + 1] = u
                    if r.wave_pos and ui.smart_farm:Get() and ui.farm_waves:Get() then
                        local low_mana = farm_mana_low(u)
                        for _, w in ipairs(S.waves) do
                            if
                                not w.owner
                                and #w.creeps >= 2
                                and distance(r.wave_pos, w.pos) < 570
                                and route_safe(pos(u), w.pos)
                                and (not low_mana or nearby_farm(u, pos(u), w.pos))
                            then
                                w.owner = id
                                break
                            end
                        end
                    end
                    local cid = S.farm_assign[id]
                    if cid then counts[cid] = (counts[cid] or 0) + 1 end
                    local pull = r.stack
                    if
                        pull
                        and not farm_mana_low(u)
                        and not Farm.gank_near(pos(u))
                        and ui.farm_stack:Get()
                        and dota_time < pull.spawn + 0.65
                        and not S.farm_disabled_camps[pull.cid]
                    then
                        pulls[pull.cid] = pull
                    end
                else
                    S.farm_assign[id] = nil
                    release_worker(u, r)
                end
            end
        end
        S.farm_claims = Farm.occupied_goals(workers)
        for _, u in ipairs(workers) do
            S.farm_worker = u
            farm_worker(u, counts, pulls, dota_time)
            S.farm_worker = nil
            local r = record(u)
            if
                r
                and r.farm_status ~= "mc_farm_wave_gold"
                and not (r.farm_status == "mc_farm_low_mp" and not S.farm_assign[index(u)])
            then
                r.wave_pos = nil
            end
        end
    end
end

do
    local font_ui, font_sm, font_fa
    local text_cache = { sizes = {}, count = 0, limit = 2048 }
    local uv0, uv1 = Vec2(0, 0), Vec2(1, 1)
    local flags = Enum.DrawFlags.RoundCornersAll
    local PAL = {
        base = Color(11, 15, 22, 234),
        cover = Color(13, 17, 24, 255),
        badge_bg = Color(9, 12, 18, 235),
        border = Color(130, 165, 200, 62),
        card = Color(20, 26, 36, 226),
        dead = Color(15, 18, 24, 175),
        ink = Color(242, 246, 250, 255),
        muted = Color(142, 154, 168, 220),
        chosen = Color(28, 52, 72, 242),
        chosen_b = Color(98, 204, 252, 235),
        hover = Color(40, 60, 78, 240),
        hp_ok = Color(96, 222, 148, 245),
        hp_warn = Color(244, 188, 82, 248),
        hp_low = Color(246, 92, 92, 252),
        danger_bg = Color(68, 22, 26, 236),
        mana = Color(78, 172, 252, 240),
        gold = Color(250, 210, 98, 250),
        cyan = Color(104, 222, 248, 250),
        purple = Color(198, 138, 255, 250),
        rail = Color(42, 52, 66, 200),
        on = Color(255, 255, 255, 250),
        off = Color(140, 150, 165, 115),
        cd_shade = Color(8, 10, 14, 168),
    }

    local function get_img(path)
        local c = S.hud.imgs[path]
        if c ~= nil then return c or nil end
        local h = Render.LoadImage(path)
        S.hud.imgs[path] = h or false
        return h or nil
    end

    local function tsize(font, size, text)
        local sizes = text_cache.sizes[font]
        if not sizes then
            sizes = {}
            text_cache.sizes[font] = sizes
        end
        local labels = sizes[size]
        if not labels then
            labels = {}
            sizes[size] = labels
        end
        local extent = labels[text]
        if not extent then
            extent = Render.TextSize(font, size, text)
            labels[text] = extent
            text_cache.count = text_cache.count + 1
        end
        return extent
    end

    local function health_color(hp)
        if hp <= 30 then return PAL.hp_low end
        if hp <= 55 then return PAL.hp_warn end
        return PAL.hp_ok
    end

    local function draw_meter(x, y, width, height, pct, color)
        local radius = height / 2
        Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), PAL.rail, radius, flags)
        if pct <= 0 then return end
        local fill = math.min(width, math.max(1, Utils.rint(width * pct / 100)))
        Render.FilledRect(Vec2(x, y), Vec2(x + fill, y + height), color, math.min(radius, fill / 2), flags)
    end

    local function health_meter(x, y, w, h, hp, loss)
        draw_meter(x, y, w, h, hp, health_color(hp))
        if loss > 0 then
            local from = math.max(0, hp - loss)
            Render.FilledRect(
                Vec2(x + w * from / 100, y),
                Vec2(x + w * hp / 100, y + h),
                hp <= 30 and PAL.hp_warn or PAL.hp_low,
                1,
                flags
            )
        end
    end

    local function draw_unit_card(x, y, width, height, alive, selected, hovered, danger, stripe)
        local bg = PAL.dead
        if alive then
            bg = danger and PAL.danger_bg or (hovered and PAL.hover) or (selected and PAL.chosen) or PAL.card
        end
        Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), bg, 4, flags)
        if alive and stripe then
            Render.FilledRect(Vec2(x, y + 2), Vec2(x + 3, y + height - 2), stripe, 1, flags)
        elseif alive and selected then
            Render.FilledRect(Vec2(x, y + 3), Vec2(x + 2, y + height - 3), PAL.chosen_b, 1, flags)
        end
        if alive and danger then Render.Rect(Vec2(x, y), Vec2(x + width, y + height), PAL.hp_low, 1, flags) end
    end

    local function draw_spell_icon(img, ab, u, ix, iy, sz, csz)
        local casting = Ability.IsInAbilityPhase(ab) or Ability.IsChannelling(ab)
        local cd = Ability.GetCooldown(ab) or 0
        local active = casting or (cd <= 0.05 and Unit.can_cast(u, ab))
        Render.Image(
            img,
            Vec2(ix, iy),
            Vec2(sz, sz),
            active and PAL.on or PAL.off,
            3,
            flags,
            uv0,
            uv1,
            active and 0.0 or 0.85
        )
        local label, tint, pct
        if casting then
            tint, pct = PAL.gold, 100
        elseif cd > 0.05 then
            local length = Ability.GetCooldownLength(ab) or 0
            if length > 0 then pct = math.max(0, 100 * (1 - cd / length)) end
            label, tint = tostring(math.ceil(cd)), PAL.ink
        elseif
            not active
            and Ability.GetLevel(ab) > 0
            and not Ability.IsHidden(ab)
            and NPC.GetMana(u) < (Ability.GetManaCost(ab) or 0)
        then
            label, tint, pct = "MP", PAL.mana, 100
        end
        if label then
            Render.FilledRect(Vec2(ix, iy), Vec2(ix + sz, iy + sz), PAL.cd_shade, 3, flags)
            local te = tsize(font_sm, csz, label)
            if te.x <= sz then
                Render.Text(
                    font_sm,
                    csz,
                    label,
                    Vec2(ix + Utils.rint((sz - te.x) / 2), iy + Utils.rint((sz - te.y) / 2)),
                    tint
                )
            end
        end
        if pct and sz >= 13 then
            local h = math.max(1, Utils.rint(sz / 11))
            draw_meter(ix + 1, iy + sz - h - 1, sz - 2, h, pct, tint)
        end
    end

    function Panel.allow_click()
        local alt = ui.hud_alt:Get()
        local ctrl = ui.hud_ctrl:Get()
        if not alt and not ctrl then return true end
        if alt and (Input.IsKeyDown(Enum.ButtonCode.KEY_LALT) or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT)) then
            return true
        end
        if
            ctrl and (Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL) or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL))
        then
            return true
        end
        return false
    end

    local function add_btn(panel, x, y, width, height)
        local index = panel.count + 1
        local button = panel.btns[index]
        if not button then
            button = {}
            panel.btns[index] = button
        end
        panel.count = index
        button.x, button.y, button.w, button.h = x, y, width, height
        button.grip, button.action, button.unit = nil, nil, nil
        local cx, cy = panel.hover_x, panel.hover_y
        return button, cx and cy and cx >= x and cx < x + width and cy >= y and cy < y + height
    end

    local function place_panel(screen, width, height, fixed_x, fixed_y, pro)
        local max_x = math.max(4, screen.x - width - 4)
        local max_y = math.max(4, screen.y - height - 4)
        local x = fixed_x or (pro and ui.pro_x:Get() or ui.hud_x:Get())
        local y = fixed_y or (pro and ui.pro_y:Get() or ui.hud_y:Get())
        if pro and x == 0 then x = screen.x - width - 18 end
        if pro and y == 0 then y = Utils.rint(math.min(screen.y * 0.41, screen.y * 0.85 - height)) end
        x, y = math.max(4, math.min(max_x, x)), math.max(4, math.min(max_y, y))
        local cx, cy = Input.GetCursorPos()
        local blocked = Input.IsInputCaptured() or Menu.Opened() or Input.IsPopupOpen()
        if blocked or fixed_x then S.hud.drag = nil end
        if S.hud.drag and cx and cy then
            x = math.max(4, math.min(max_x, Utils.rint(cx - S.hud.drag.dx)))
            y = math.max(4, math.min(max_y, Utils.rint(cy - S.hud.drag.dy)))
        end

        local panel = S.hud.panel
        if not panel then
            panel = { btns = {} }
            S.hud.panel = panel
        end
        panel.x, panel.y, panel.max_x, panel.max_y = x, y, max_x, max_y
        panel.width, panel.height = width, height
        panel.pro = pro
        local can_hover = not blocked and not S.hud.drag and Panel.allow_click()
        panel.count = 0
        panel.hover_x, panel.hover_y = can_hover and cx, can_hover and cy
        return panel
    end

    local function trim_buttons(panel)
        for i = panel.count + 1, #panel.btns do
            panel.btns[i] = nil
        end
    end

    local function draw_hud_tip(panel, screen, scale, text, glyph, color)
        local pad, gap = math.max(3, Utils.rint(4 * scale)), math.max(2, Utils.rint(3 * scale))
        local text_size = math.max(9, Utils.rint(11 * scale))
        local glyph_size = math.max(8, Utils.rint(10 * scale))
        local extent = tsize(font_sm, text_size, text)
        local width, height = extent.x + glyph_size + gap + 3 * pad, extent.y + 2 * pad
        local x = math.max(4, math.min(panel.x + panel.width - width, screen.x - width - 4))
        local y = panel.y + panel.height + gap
        if y + height > screen.y - 4 then y = math.max(4, panel.y - gap - height) end
        Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), PAL.base, 4, flags)
        local inset = math.floor(1.5 * pad)
        Render.Text(font_fa, glyph_size, glyph, Vec2(x + inset, y + pad), color)
        Render.Text(font_sm, text_size, text, Vec2(x + inset + glyph_size + gap, y + pad), PAL.ink)
    end

    local function portrait_bounds_valid(b, screen)
        return b
            and b.w
            and b.h
            and b.x
            and b.y
            and b.w > 0
            and b.h > 0
            and b.x >= 0
            and b.y > 0
            and b.x + b.w <= screen.x
            and b.y + b.h <= screen.y
    end

    local function hero_display_rows()
        if not Panorama or not Panorama.GetPanelByName then return end
        local display = Panorama.GetPanelByName("DOTAHeroDisplay", true)
        local active = display and display:IsValid()
        local container = active and display:FindChildTraverse("HeroDisplayRowContainer")
        if not container or not container:IsValid() then
            container = Panorama.GetPanelByName("HeroDisplayRowContainer", false)
        end
        if container and container:IsValid() then return container, true end
        return nil, active
    end

    local function native_portrait_slots(screen, count)
        local container, active = hero_display_rows()
        if not container then return active and {} or nil end

        local ancestor = container
        while ancestor and ancestor:IsValid() do
            if not ancestor:IsVisible() or ancestor:HasClass("Hidden") then return {} end
            ancestor = ancestor:GetParent()
        end

        local slots, index = {}, 0
        for child = 0, container:GetChildCount() - 1 do
            local row = container:GetChild(child)
            if row and row:IsValid() and row:GetPanelType() == "DOTAHeroDisplayRow" then
                index = index + 1
                if index > count then break end
                if row:IsVisible() and not row:HasClass("Hidden") then
                    local frame = row:FindChildTraverse("HeroDisplayContainer")
                    if frame and frame:IsValid() and frame:IsVisible() and not frame:HasClass("Hidden") then
                        local image = row:FindChildTraverse("HeroDisplayImage")
                        if not image or not image:IsValid() then image = frame end
                        if image:IsVisible() and not image:HasClass("Hidden") then
                            local b = image:GetBounds(true)
                            if not portrait_bounds_valid(b, screen) then b = image:GetBounds() end
                            if portrait_bounds_valid(b, screen) then
                                slots[index] =
                                    { x = b.x, y = b.y, w = b.w, h = b.h, right = b.x + b.w, cy = b.y + b.h * 0.5 }
                            end
                        end
                    end
                end
            end
        end
        return slots
    end

    local function portrait_slots(screen, count, now)
        local cache = S.hud.portraits
        if cache and cache.w == screen.x and cache.h == screen.y and cache.count == count then
            if now >= cache.at and (now - cache.at < 0.25 or (S.hud.hidden_rows and cache.slots[1])) then
                return cache.slots
            end
        elseif cache then
            Panel.restore_portraits()
            cache = nil
        end
        local slots = native_portrait_slots(screen, count)
        local native = slots ~= nil or (cache and cache.native)
        if not slots then
            slots = {}
            if not native then
                local scale = screen.y / 1080
                for i = 1, count do
                    local w, h = 64 * scale, 64 * scale
                    local x, y = 12 * scale, (140 + (i - 1) * 76) * scale
                    slots[i] = { x = x, y = y, w = w, h = h, right = x + w, cy = y + h * 0.5 }
                end
            end
        end
        S.hud.portraits = { w = screen.x, h = screen.y, count = count, at = now, slots = slots, native = native }
        return slots
    end

    local function valid_portrait(row) return row and row:IsValid() and row:GetPanelType() == "DOTAHeroDisplayRow" end

    function Panel.restore_portraits()
        local rows = S.hud.hidden_rows
        if not rows then return end
        for row in pairs(rows) do
            if valid_portrait(row) and not row:IsVisible() then row:SetVisible(true) end
        end
        S.hud.hidden_rows, S.hud.rows_next, S.hud.portraits = nil, nil, nil
    end

    local function hide_native_portraits()
        if S.hud.rows_next and S.now < S.hud.rows_next then return end
        S.hud.rows_next = S.now + 0.35
        local container = hero_display_rows()
        if not container then return end
        local hidden = S.hud.hidden_rows or {}
        for row in pairs(hidden) do
            if not valid_portrait(row) then hidden[row] = nil end
        end
        for child = 0, container:GetChildCount() - 1 do
            local row = container:GetChild(child)
            if valid_portrait(row) and row:IsVisible() and not row:HasClass("Hidden") then
                hidden[row] = true
                row:SetVisible(false)
            end
        end
        S.hud.hidden_rows = next(hidden) and hidden or nil
    end

    local function duration_label(sample, name_key, language)
        if sample.label and sample.language == language then return sample.label end
        local name = L(name_key)
        if sample.mean_ms then
            sample.label = string.format(L("mc_perf_format"), name, sample.mean_ms, sample.peak_ms)
        else
            sample.label = string.format(L("mc_perf_wait"), name)
        end
        sample.language = language
        return sample.label
    end

    function Panel.draw_performance(hud_visible, screen)
        if not performance.clock then
            local text = L("mc_perf_unavailable")
            local w = tsize(font_sm, 11, text).x + 16
            local x, y = math.max(4, screen.x - w - 12), 12
            Render.FilledRect(Vec2(x, y), Vec2(x + w, y + 24), PAL.base, 5, flags)
            Render.Text(font_sm, 11, text, Vec2(x + 8, y + 6), PAL.ink)
            return
        end
        local language = localization.GetLanguage()
        local lines = {}
        lines[#lines + 1] = hud_visible and duration_label(performance.hud, "mc_perf_hud", language)
            or L("mc_perf_hidden")
        lines[#lines + 1] = duration_label(performance.update, "mc_perf_update", language)
        if performance.approximate then lines[#lines + 1] = L("mc_perf_fallback") end
        for _, item in ipairs(performance.details) do
            local sample = item[1]
            if sample.mean_ms and sample.mean_ms > 0.01 then
                lines[#lines + 1] = string.format(L("mc_perf_detail"), L(item[2]), sample.mean_ms)
            end
        end
        local max_w = 0
        for _, line in ipairs(lines) do
            max_w = math.max(max_w, tsize(font_sm, 11, line).x)
        end
        local width = max_w + 16
        local height = 8 + #lines * 16
        local x, y = math.max(4, screen.x - width - 12), 12
        Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), PAL.base, 5, flags)
        for i, line in ipairs(lines) do
            Render.Text(font_sm, 11, line, Vec2(x + 8, y + 4 + (i - 1) * 16), PAL.ink)
        end
    end

    local function load_face(name, weight) return Render.LoadFont(name, Enum.FontCreate.FONTFLAG_ANTIALIAS, weight) end
    local function init_fonts()
        if font_ui and font_sm and font_fa then return end
        font_ui = load_face("MuseoSansEx", Enum.FontWeight.BOLD) or load_face("Inter", Enum.FontWeight.BOLD)
        font_sm = load_face("MuseoSansEx", Enum.FontWeight.MEDIUM) or font_ui
        font_fa = font_fa or Render.LoadFont("FontAwesomeEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 400) or font_ui
        text_cache.sizes, text_cache.count = {}, 0
    end
    local function center(font, size, caption, x, y, color)
        local extent = tsize(font, size, caption)
        Render.Text(font, size, caption, Vec2(Utils.rint(x - extent.x / 2), Utils.rint(y - extent.y / 2)), color)
    end
    local function missing_mana()
        local count, ready, short = 0, 0, 0
        for i = 2, #S.units do
            local u = S.units[i]
            if alive(u) and not Unit.is_anchor(u) then
                local a = NPC.GetAbility(u, K.POOF)
                if a and Ability.GetLevel(a) > 0 and not Ability.IsHidden(a) then
                    count = count + 1
                    if NPC.GetMana(u) < Ability.GetManaCost(a) then
                        short = short + 1
                    else
                        ready = ready + 1
                    end
                end
            end
        end
        if short > 0 then
            return string.format(L(ready == 0 and "mc_mana_no_combo" or "mc_mana_low_combo"), ready, count),
                string.format(L(ready == 0 and "mc_mana_tag_no" or "mc_mana_tag_low"), ready, count)
        end
    end
    local function badge(x, y, label, bg, tint, size)
        local extent = tsize(font_sm, size, label)
        local w, h = extent.x + 8, extent.y + 4
        local left, top = Utils.rint(x - w / 2), Utils.rint(y - h / 2)
        Render.FilledRect(Vec2(left, top), Vec2(left + w, top + h), bg, 3, flags)
        center(font_sm, size, label, x, y, tint)
        return left, top, w, h
    end
    local function head_numbers()
        if not ui.hud_head_nums:Get() then return end
        local show_poof = ui.hud_head_poof:Get()
        for i, u in ipairs(S.units) do
            if not absent(u) and not Entity.IsDormant(u) then
                local sp, visible = Render.WorldToScreen(pos(u) + Vector(0, 0, NPC.GetHealthBarOffset(u) or 180))
                if visible then
                    local x, y = sp.x - 61, sp.y - 4
                    local tint = S.sel[index(u)] and PAL.chosen_b
                        or (Unit.is_anchor(u) and PAL.cyan or (i == 1 and PAL.gold or PAL.ink))
                    badge(x, y, tostring(i), PAL.badge_bg, tint, 11)
                    local a = show_poof and NPC.GetAbility(u, K.POOF)
                    if a and Ability.GetLevel(a) > 0 then
                        local cd, length = Ability.GetCooldown(a) or 0, Ability.GetCooldownLength(a) or 0
                        local pct = cd <= 0 and 100
                            or (length > 0 and math.max(0, math.min(100, 100 * (1 - cd / length))) or 0)
                        local color = cd > 0 and PAL.hp_warn
                            or (NPC.GetMana(u) < Ability.GetManaCost(a) and PAL.mana or PAL.cyan)
                        draw_meter(x - 10, y + 10, 20, 3, pct, color)
                    end
                end
            end
        end
    end
    local function bounty_rows(rec)
        if rec.tooltip_rows then return rec.tooltip_rows end
        local rows, groups = {}, {}
        for _, entry in ipairs(rec.bounties) do
            local amount = Farm.gold_range(entry.low, entry.high)
            local key = entry.name .. ":" .. amount
            local row = groups[key]
            if not row then
                local name = GameLocalizer.FindNPC(entry.name)
                if not name or name == "" or name == entry.name then
                    name = entry.name:gsub("^npc_dota_neutral_", ""):gsub("_", " ")
                end
                row = { name = name, amount = amount, count = 0 }
                rows[#rows + 1], groups[key] = row, row
            end
            row.count = row.count + 1
        end
        table.sort(rows, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.amount < b.amount
        end)
        for _, row in ipairs(rows) do
            if row.count > 1 then row.name = row.name .. " ×" .. row.count end
        end
        rec.tooltip_rows = rows
        return rows
    end
    local function camp_details(camp, mouse_x, mouse_y, screen)
        local rec = S.camp_intel[camp.id]
        local rows = rec and rec.bounties and bounty_rows(rec) or {}
        local size = math.max(10, math.min(17, Utils.rint(12 * screen.y / 1080)))
        local pad = math.ceil(size * 0.55)
        local step = math.ceil(tsize(font_sm, size, "Ag").y) + 4
        local title = L("mc_camp_bounties")
        local footer = L("mc_camp_total")
        local total = rec and rec.gold_label or "?"
        local empty = #rows == 0
        if empty then title = L(FogOfWar.IsPointVisible(camp.pos) and "mc_camp_no_creeps" or "mc_camp_fog") end
        local name_w, amount_w = 0, tsize(font_ui, size, total).x
        for _, row in ipairs(rows) do
            name_w = math.max(name_w, tsize(font_sm, size, row.name).x)
            amount_w = math.max(amount_w, tsize(font_sm, size, row.amount).x)
        end
        local rates = {}
        if not empty and not S.farm_disabled_camps[camp.id] then
            for i, u in ipairs(S.units) do
                local r = record(u)
                if r and r.farm_rate and S.farm_assign[index(u)] == camp.id and not r.stack and not S.target then
                    rates[#rates + 1] = string.format(L("mc_camp_gpm"), i, Utils.rint(r.farm_rate))
                end
            end
        end
        local max_rows = math.max(1, math.floor((screen.y - 12 - 2 * pad) / step) - 2 - #rates)
        local columns = math.max(1, math.ceil(#rows / max_rows))
        local column_w = name_w + amount_w + 3 * pad
        local width = tsize(font_ui, size, title).x + 2 * pad
        local height = step + 2 * pad
        if not empty then
            width = math.max(width, columns * column_w + pad, tsize(font_ui, size, footer).x + amount_w + 4 * pad)
            height = height + (math.min(max_rows, #rows) + 1 + #rates) * step
            for _, label in ipairs(rates) do
                width = math.max(width, tsize(font_sm, size, label).x + 2 * pad)
            end
        end
        local x, y = mouse_x + 14, mouse_y + 16
        if x + width > screen.x - 4 then x = mouse_x - width - 10 end
        if y + height > screen.y - 4 then y = mouse_y - height - 10 end
        x, y = math.max(4, math.min(x, screen.x - width - 4)), math.max(4, math.min(y, screen.y - height - 4))
        Render.FilledRect(Vec2(x, y), Vec2(x + width, y + height), PAL.cover, 4, flags)
        Render.Rect(Vec2(x, y), Vec2(x + width, y + height), PAL.border, 4, flags, 1)
        Render.Text(font_ui, size, title, Vec2(x + pad, y + pad), PAL.gold)
        if empty then return end
        for i, row in ipairs(rows) do
            local col = math.floor((i - 1) / max_rows)
            local top = y + pad + (1 + (i - 1) % max_rows) * step
            local left = x + pad + col * column_w
            local right = columns == 1 and x + width - pad or left + column_w - pad
            Render.Text(font_sm, size, row.name, Vec2(left, top), PAL.ink)
            Render.Text(font_sm, size, row.amount, Vec2(right - tsize(font_sm, size, row.amount).x, top), PAL.gold)
        end
        local bottom = y + height - pad - (1 + #rates) * step
        Render.Text(font_ui, size, footer, Vec2(x + pad, bottom), PAL.ink)
        Render.Text(font_ui, size, total, Vec2(x + width - pad - tsize(font_ui, size, total).x, bottom), PAL.gold)
        for i, label in ipairs(rates) do
            Render.Text(font_sm, size, label, Vec2(x + pad, bottom + i * step), PAL.ink)
        end
    end
    local function camp_markers()
        local buttons, count = S.camp_btns, 0
        if not ui.farm_enable:Get() or not ui.farm_markers:Get() then
            Utils.clear_list(buttons)
            return
        end
        local assigned = S.hud.assigned or {}
        S.hud.assigned = assigned
        for id in pairs(assigned) do
            assigned[id] = nil
        end
        for i, u in ipairs(S.units) do
            local r = record(u)
            local id = r and S.farm_assign[index(u)]
            if id then
                local plan = r.stack
                local label = "#" .. i
                if plan and plan.cid == id and ui.farm_stack:Get() then
                    if plan.pull_at then
                        label = string.format(L("mc_stack_pulling"), i)
                    else
                        local time = string.format("%.1f", plan.second)
                        if localization.GetLanguage() == "ru" then time = time:gsub("%.", ",") end
                        label = string.format(L("mc_stack_at"), i, time)
                    end
                end
                assigned[id] = assigned[id] and (assigned[id] .. " " .. label) or label
            end
        end
        local mouse_x, mouse_y, hovered
        if
            (Input.IsKeyDown(Enum.ButtonCode.KEY_LALT) or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT))
            and not Input.IsInputCaptured()
            and not Menu.Opened()
            and not Input.IsPopupOpen()
        then
            mouse_x, mouse_y = Input.GetCursorPos()
        end
        for _, c in ipairs(S.camps) do
            local point, visible = Render.WorldToScreen(c.marker)
            if visible then
                local rec = S.camp_intel[c.id]
                local off = S.farm_disabled_camps[c.id]
                local label = assigned[c.id]
                if off then
                    label = "X"
                else
                    local gold = rec and rec.gold_label
                    if gold then label = label and (label .. " " .. gold) or gold end
                    if (S.stack_success[c.id] or -math.huge) > S.now then
                        local stacked = L("mc_stack_ok")
                        label = label and (label .. " " .. stacked) or stacked
                    end
                    if not label then label = (S.farm_cleared[c.id] or -math.huge) > S.now and "-" or "+" end
                end
                local tint = off and PAL.hp_low or (assigned[c.id] and PAL.hp_ok or PAL.gold)
                if not off and ui.smart_farm:Get() and ui.risk_map:Get() and c.risk and c.risk > 0 then
                    label = label .. " · " .. c.risk
                    if c.risk == 100 then
                        tint = PAL.hp_low
                    elseif c.risk >= 25 then
                        tint = PAL.hp_warn
                    end
                end
                local x, y, w, h = badge(point.x, point.y, label, PAL.badge_bg, tint, 10)
                count = count + 1
                local button = buttons[count] or {}
                button.cid, button.x, button.y, button.w, button.h = c.id, x, y, w, h
                buttons[count] = button
                if
                    not hovered
                    and mouse_x
                    and mouse_y
                    and mouse_x >= x
                    and mouse_x < x + w
                    and mouse_y >= y
                    and mouse_y < y + h
                then
                    hovered = c
                end
            end
        end
        Utils.clear_list(buttons, count)
        return hovered, mouse_x, mouse_y
    end
    local spell_slots = {
        { name = K.NET, image = K.ICON_NET },
        { name = K.POOF, image = K.ICON_POOF },
        { name = K.DIG, image = K.ICON_DIG },
    }
    local function spell_icons(u, x, y, size, sc)
        local gap = math.max(1, Utils.rint(2 * sc))
        for i, slot in ipairs(spell_slots) do
            local a = NPC.GetAbility(u, slot.name)
            local path = slot.image
            if slot.name == K.DIG and (not a or Ability.IsHidden(a) or Ability.GetLevel(a) == 0) then
                a = Unit.get_blink(u, true)
                if a then path = "panorama/images/items/" .. Ability.GetName(a):sub(6) .. "_png.vtex_c" end
            end
            local image = a and get_img(path)
            if image then
                draw_spell_icon(image, a, u, x + (i - 1) * (size + gap), y, size, math.max(7, Utils.rint(size * 0.49)))
            end
        end
    end
    local function vitals(u, r)
        local maxhp = Entity.GetMaxHealth(u)
        local hp = maxhp > 0 and math.min(100, math.max(0, 100 * Entity.GetHealth(u) / maxhp)) or 0
        local show = ui.smart:Get() and ui.incoming:Get()
        local f = show and r.forecast
        local loss = f and math.min(hp, f.loss) or 0
        local lethal = show and r.wg_lethal and r.wg_lethal > S.now
        return hp, loss, lethal, f
    end

    local function unit_hint(panel, u, i, status, f)
        if not ui.hud_tips:Get() then return end
        local hp = Utils.rint(Entity.GetHealth(u))
        local maxhp = Utils.rint(Entity.GetMaxHealth(u))
        local mp = Utils.rint(NPC.GetMana(u))
        local maxmp = Utils.rint(NPC.GetMaxMana(u))
        local lines = { string.format("#%d  HP %d/%d  MP %d/%d", i, hp, maxhp, mp, maxmp) }
        if f and f.damage and f.damage > 0 then
            lines[#lines + 1] = string.format(L("mc_hint_damage"), Utils.rint(f.damage), f.first or 0)
        elseif f and f.control and f.control < math.huge then
            lines[#lines + 1] = string.format(L("mc_hint_control"), f.control)
        end
        if status and status ~= "" then lines[#lines + 1] = status end
        if targetable(S.target) then
            local hp_percent = Unit.hp_pct(S.target)
            if hp_percent <= 22 then lines[#lines + 1] = string.format(L("mc_hint_target"), hp_percent) end
        end
        panel.tip = table.concat(lines, "\n")
        panel.tip_glyph = "\u{f05a}"
    end

    local function card(panel, u, i, x, y, w, h, sc, layout)
        local r = record(u)
        local live = r and alive(u)
        local chosen = live and S.sel[index(u)]
        local b, hover = add_btn(panel, x, y, w, h)
        b.unit = live and u or nil
        local hp, loss, lethal, f = 0, 0
        if live then
            hp, loss, lethal, f = vitals(u, r)
        end
        local stripe
        if live then
            if lethal or hp - loss <= 30 then
                stripe = PAL.hp_low
            elseif Unit.is_anchor(u) then
                stripe = PAL.cyan
            elseif Unit.is_saving(u, S.now) then
                stripe = PAL.hp_warn
            elseif S.farm_assign[index(u)] then
                stripe = PAL.gold
            elseif chosen then
                stripe = PAL.chosen_b
            end
        end
        draw_unit_card(x, y, w, h, live, chosen, hover, live and (lethal or hp - loss <= 30), stripe)
        local col, compact = layout == "cols", layout == "compact"
        local mid = y + h / 2
        local num = math.max(8, Utils.rint((col and 11 or 13) * sc))
        local sx = x + 11 * sc
        center(
            font_ui,
            num,
            tostring(i),
            sx,
            col and y + 8 * sc or mid,
            i == 1 and PAL.gold or (chosen and PAL.cyan or PAL.ink)
        )
        if not live then
            center(
                font_sm,
                math.max(8, Utils.rint(10 * sc)),
                string.format(L("mc_seconds"), Unit.respawn_rem(u, S.now)),
                col and x + w / 2 or x + w * 0.56,
                col and y + h * 0.62 or mid,
                PAL.hp_warn
            )
            return
        end
        local status, tint
        if not col or hover then
            status, tint = Panel.tactical_state(u, r)
        end
        if hover then unit_hint(panel, u, i, status, f) end
        local mp = Unit.mp_pct(u)
        local pad = Utils.rint(4 * sc)
        local size = Utils.rint((col and 12 or 22) * sc)
        local small = math.max(7, Utils.rint(10 * sc))
        local caption = math.ceil(hp) .. "%"
        if col then
            center(font_sm, small, caption, x + w - 17 * sc, y + 8 * sc, health_color(hp))
            spell_icons(u, x + pad, y + Utils.rint(16 * sc), size, sc)
            health_meter(x + pad, y + h - 10 * sc, w - 2 * pad, 4 * sc, hp, loss)
            draw_meter(x + pad, y + h - 5 * sc, w - 2 * pad, 2 * sc, mp, PAL.mana)
        elseif compact then
            local right = x + w - 35 * sc
            local glyph = lethal and "\u{f071}"
                or (Unit.is_anchor(u) and "\u{f13d}")
                or (Unit.is_saving(u, S.now) and "\u{f004}")
                or (S.farm_assign[index(u)] and "\u{f1bb}")
            if glyph then center(font_fa, small, glyph, x + 27 * sc, mid, lethal and PAL.hp_low or tint) end
            health_meter(x + 37 * sc, mid - 4 * sc, right - x - 37 * sc, 5 * sc, hp, loss)
            draw_meter(x + 37 * sc, mid + 2 * sc, right - x - 37 * sc, 2 * sc, mp, PAL.mana)
            center(font_sm, small, caption, x + w - 17 * sc, mid, PAL.ink)
        else
            local icons = x + w - pad - 3 * size - 2 * math.max(1, Utils.rint(2 * sc))
            local left, right = x + 23 * sc, icons - 6 * sc
            local label = lethal and string.format(L("mc_wg_clock"), r.wg_lethal - S.now) or status
            if lethal then tint = PAL.hp_low end
            local fs = math.max(8, Utils.rint(11 * sc))
            local tw = tsize(font_sm, small, caption).x
            local room = right - left - tw - 3 * sc
            if tsize(font_ui, fs, label).x > room and r.dodge and not lethal then label = L("mc_pro_dodge") end
            if tsize(font_ui, fs, label).x > room then fs = math.max(7, Utils.rint(9 * sc)) end
            if tsize(font_ui, fs, label).x <= room then
                Render.Text(font_ui, fs, label, Vec2(left, y + Utils.rint(3 * sc)), tint)
            end
            Render.Text(font_sm, small, caption, Vec2(right - tw, y + Utils.rint(3 * sc)), PAL.ink)
            health_meter(left, y + h - 15 * sc, right - left, 6 * sc, hp, loss)
            draw_meter(left, y + h - 7 * sc, right - left, 3 * sc, mp, PAL.mana)
            spell_icons(u, icons, Utils.rint(mid - size / 2), size, sc)
        end
    end
    local toolbar_items = {
        { action = "all", glyph = "\u{f0c0}", icon = K.ICON_GROUP, tip = "mc_hud_tip_all" },
        { action = "farm", glyph = "\u{f1bb}", icon = K.ICON_FARM },
        { action = "anchor", glyph = "\u{f13d}", icon = K.ICON_ANCHOR },
        { action = "layout", glyph = "\u{f0db}", tip = "mc_hud_tip_layout" },
    }
    local function toolbar(panel, x, y, width, h, sc, dock, pro)
        local farm_button, anchor_button = toolbar_items[2], toolbar_items[3]
        farm_button.on, anchor_button.on = ui.farm_enable:Get(), ui.anchor:Get()
        farm_button.tip = farm_button.on and "mc_hud_tip_farm_on" or "mc_hud_tip_farm_off"
        anchor_button.tip = anchor_button.on and "mc_hud_tip_anchor_on" or "mc_hud_tip_anchor_off"
        local gap = math.max(1, Utils.rint(2 * sc))
        if not dock and not pro then
            local grip_width = math.min(20 * sc, width * 0.13)
            local grip = add_btn(panel, x, y, grip_width, h)
            grip.grip = true
            center(font_ui, math.max(8, Utils.rint(10 * sc)), "···", x + grip_width / 2, y + h / 2, PAL.muted)
            x, width = x + grip_width + gap, width - grip_width - gap
        end
        local bw = math.floor((width - (#toolbar_items - 1) * gap) / #toolbar_items)
        for _, e in ipairs(toolbar_items) do
            local b, hover = add_btn(panel, x, y, bw, h)
            b.action = e.action
            Render.FilledRect(
                Vec2(x, y),
                Vec2(x + bw, y + h),
                hover and PAL.hover or (e.on and PAL.chosen or PAL.card),
                3,
                flags
            )
            local img = e.icon and get_img(e.icon)
            if img then
                local size = math.min(bw, h) - 3
                Render.Image(
                    img,
                    Vec2(x + (bw - size) / 2, y + (h - size) / 2),
                    Vec2(size, size),
                    PAL.on,
                    1,
                    flags,
                    uv0,
                    uv1,
                    0
                )
            else
                center(font_fa, math.max(8, Utils.rint(11 * sc)), e.glyph, x + bw / 2, y + h / 2, PAL.ink)
            end
            if e.on then
                Render.FilledRect(Vec2(x + bw * 0.24, y + h - 2 * sc), Vec2(x + bw * 0.76, y + h), PAL.hp_ok, sc, flags)
            end
            if hover and ui.hud_tips:Get() then
                panel.tip, panel.tip_glyph = L(e.tip), e.glyph
            end
            x = x + bw + gap
        end
    end
    function Panel.tactical_state(u, r)
        if NPC.HasModifier(u, K.MOD_DIG) then return L("mc_dodge_dig"), PAL.cyan end
        if NPC.HasModifier(u, "modifier_meepo_fling_held") then return L("mc_capture_carried"), PAL.cyan end
        if r.spawn_guard then return L("mc_spawn_guard"), PAL.cyan end
        if not commandable(u) then return L("mc_pro_cc"), PAL.hp_low end
        local d = r.dodge
        if d and S.now < d.retry_at then return L("mc_pro_dodge") .. " · " .. L(Dodge.actions[d.action]), PAL.cyan end
        if Unit.is_saving(u, S.now) then return L("mc_pro_save"), PAL.cyan end
        local task = S.cb and S.cb.tasks[index(u)]
        if task and (r.external_until or -math.huge) <= S.now then
            return L(task.creep and "mc_blocking" or "mc_guide"), PAL.cyan
        end
        if manually_controlled(r) or (r.manual > S.now and not S.target) then
            return L("mc_pro_manual"), PAL.purple, "manual"
        end
        if (r.external_until or -math.huge) > S.now then return L("mc_pro_external"), PAL.purple end
        if Unit.is_anchor(u) then return L("mc_pro_anchor"), PAL.cyan end
        if u == S.combo_cover and Rescue.field_ready(S.main, u) then return L("mc_field_cover"), PAL.cyan end
        if r.combat_poof or r.precast or NPC.IsChannellingAbility(u) then return L("mc_pro_cast"), PAL.cyan end
        if S.target and S.farm_suspended then return L("mc_pro_combo"), PAL.hp_warn end
        if ui.farm_enable:Get() and not S.farm_suspended then
            if r.stack then return L("mc_pro_pull"), PAL.gold end
            if r.farm_status == "mc_farm_heal" then return L("mc_pro_regen"), PAL.hp_ok end
            if r.farm_status == "mc_farm_flee" then return L("mc_pro_back"), PAL.hp_warn end
            if r.farm_status == "mc_farm_low_mp" then return L("mc_farm_low_mp"), PAL.hp_warn end
            if r.farm_status == "mc_farm_wait" then return L("mc_pro_wait"), PAL.muted end
            if r.farm_status == "mc_farm_wave_gold" then
                return r.farm_gold and string.format(L("mc_farm_wave_gold"), r.farm_gold) or L("mc_pro_wave"),
                    PAL.gold,
                    "farm"
            end
            if r.farm_status == "mc_farm_camp_gold" or S.farm_assign[index(u)] then
                return r.farm_gold and string.format(L("mc_farm_camp_gold"), r.farm_gold) or L("mc_pro_farm"),
                    PAL.gold,
                    "farm"
            end
        end
        if NPC.IsAttacking(u) then return L("mc_pro_attack"), PAL.ink end
        if NPC.IsRunning(u) then return L("mc_pro_move"), PAL.ink end
        return L("mc_pro_idle"), PAL.muted
    end

    function Panel.tactical_row(panel, u, i, x, y, w, h, sc)
        local r = record(u)
        local live = r and alive(u)
        local selected = live and S.sel[index(u)]
        local b, hover = add_btn(panel, x, y, w, h)
        b.unit = live and u or nil
        local hp, loss, lethal, f = 0, 0
        if live then
            hp, loss, lethal, f = vitals(u, r)
        end
        local urgent = live and (lethal or hp - loss <= 30)
        local stripe
        if live then
            if urgent then
                stripe = PAL.hp_low
            elseif Unit.is_anchor(u) then
                stripe = PAL.cyan
            elseif Unit.is_saving(u, S.now) then
                stripe = PAL.hp_warn
            elseif S.farm_assign[index(u)] then
                stripe = PAL.gold
            elseif selected then
                stripe = PAL.chosen_b
            end
        end
        draw_unit_card(x, y, w, h, live, selected, hover, urgent, stripe)
        local size = math.max(8, Utils.rint(11 * sc))
        local small = math.max(7, Utils.rint(10 * sc))
        local mid = y + h / 2
        local accent = i == 1 and PAL.gold or (selected and PAL.cyan or PAL.muted)
        Render.FilledRect(Vec2(x + 6 * sc, mid - 12 * sc), Vec2(x + 30 * sc, mid + 12 * sc), PAL.base, 5 * sc, flags)
        center(font_ui, Utils.rint(14 * sc), tostring(i), x + 18 * sc, mid, live and accent or PAL.muted)
        if not live then
            center(
                font_sm,
                size,
                string.format(L("mc_pro_dead"), Unit.respawn_rem(u, S.now)),
                x + w * 0.54,
                mid,
                PAL.hp_warn
            )
            return
        end
        local left, right = x + 38 * sc, x + 201 * sc
        local status, tint, mode = Panel.tactical_state(u, r)
        local info, info_color
        if lethal then
            info, info_color = string.format(L("mc_wg_clock"), r.wg_lethal - S.now), PAL.hp_low
        elseif f then
            info = f.damage > 0 and string.format(L("mc_pro_hit"), Utils.rint(f.damage)) or L("mc_pro_control")
            info_color = PAL.hp_low
        elseif
            r.farm_rate
            and ui.farm_enable:Get()
            and ui.smart_farm:Get()
            and ui.farm_est:Get()
            and not S.farm_suspended
            and mode == "farm"
        then
            info, info_color = "~" .. Utils.rint(r.farm_rate) .. " GPM", PAL.gold
        elseif r.manual > S.now and mode == "manual" then
            info, info_color = string.format(L("mc_seconds"), math.ceil(r.manual - S.now)), PAL.purple
        end
        local end_x = right
        if info then
            end_x = right - tsize(font_sm, small, info).x
            Render.Text(font_sm, small, info, Vec2(end_x, y + 4 * sc), info_color)
            end_x = end_x - 5 * sc
        end
        local title = status
        if tsize(font_ui, size, title).x > end_x - left and r.dodge then title = L("mc_pro_dodge") end
        local fit = math.min(size, math.floor(size * (end_x - left) / math.max(1, tsize(font_ui, size, title).x)))
        Render.Text(font_ui, math.max(7, fit), title, Vec2(left, y + 3 * sc), tint)
        local bar_w = right - left - 34 * sc
        local mp = math.max(0, math.min(100, Unit.mp_pct(u)))
        local bar_y, bar_h = y + 20 * sc, 6 * sc
        health_meter(left, bar_y, bar_w, bar_h, hp, loss)
        draw_meter(left, y + 33 * sc, bar_w, 3 * sc, mp, PAL.mana)
        center(font_sm, small, math.ceil(hp) .. "%", right - 14 * sc, bar_y + 3 * sc, PAL.ink)
        center(font_sm, small, Utils.rint(mp) .. "%", right - 14 * sc, y + 34 * sc, PAL.mana)
        local icon_size = Utils.rint(22 * sc)
        spell_icons(u, x + 210 * sc, Utils.rint(mid - icon_size / 2), icon_size, sc)
        if hover then unit_hint(panel, u, i, status, f) end
    end

    function Panel.tactical_panel(screen)
        local n = #S.units
        if n == 0 then
            S.hud.panel = nil
            return
        end
        local sc = math.min(ui.hud_scale:Get() / 100, (screen.x - 12) / 302, (screen.y - 12) / (66 + 47 * n))
        local w, h = Utils.rint(302 * sc), Utils.rint((66 + 47 * n) * sc)
        local panel = place_panel(screen, w, h, nil, nil, true)
        local x, y = panel.x, panel.y
        panel.tip, panel.tip_glyph = nil, nil
        local inset = Utils.rint(6 * sc)
        Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), PAL.base, 7 * sc, flags)
        local weakest, lowest, slot, live = Unit.weakest()
        local split = x + 183 * sc
        local grip, over = add_btn(panel, x, y, split - x, 32 * sc)
        grip.grip = true
        if over and ui.hud_tips:Get() then
            panel.tip, panel.tip_glyph = L("mc_pro_drag"), "\u{f047}"
        end
        local icon = get_img(K.ICON_MEEPO)
        if icon then
            Render.Image(icon, Vec2(x + 9 * sc, y + 5 * sc), Vec2(22 * sc, 22 * sc), PAL.on, 3, flags, uv0, uv1, 0)
        end
        center(font_ui, Utils.rint(12 * sc), "MEEPO", x + 58 * sc, y + 16 * sc, PAL.ink)
        center(font_ui, Utils.rint(12 * sc), "PRO", x + 97 * sc, y + 16 * sc, PAL.cyan)
        center(font_sm, Utils.rint(11 * sc), live .. "/" .. n, x + 130 * sc, y + 16 * sc, PAL.muted)
        center(font_ui, Utils.rint(12 * sc), "···", x + 161 * sc, y + 15 * sc, over and PAL.cyan or PAL.muted)
        local pick, hover = add_btn(panel, split, y + 5 * sc, 112 * sc, 22 * sc)
        pick.action, pick.unit = "weakest", weakest
        if hover and ui.hud_tips:Get() then
            panel.tip, panel.tip_glyph = L("mc_pro_weak"), "\u{f004}"
        end
        local text = slot and string.format("%s  #%d  %d%%", L("mc_pro_focus"), slot, math.ceil(lowest))
            or L("mc_pro_empty")
        Render.FilledRect(
            Vec2(split, y + 5 * sc),
            Vec2(split + 112 * sc, y + 27 * sc),
            hover and PAL.hover or PAL.card,
            4 * sc,
            flags
        )
        center(
            font_ui,
            Utils.rint(10 * sc),
            text,
            split + 56 * sc,
            y + 16 * sc,
            slot and health_color(lowest) or PAL.muted
        )
        for i, u in ipairs(S.units) do
            Panel.tactical_row(
                panel,
                u,
                i,
                x + inset,
                y + Utils.rint((33 + (i - 1) * 47) * sc),
                w - inset * 2,
                Utils.rint(44 * sc),
                sc
            )
        end
        toolbar(panel, x + inset, y + h - Utils.rint(28 * sc), w - inset * 2, Utils.rint(22 * sc), sc, false, true)
        trim_buttons(panel)
        if panel.tip then draw_hud_tip(panel, screen, sc, panel.tip, panel.tip_glyph, PAL.ink) end
    end

    local function portrait_image() return get_img(K.PORTRAIT_MEEPO) or get_img(K.ICON_MEEPO) end

    local function portrait_uv(img)
        local size = Render.ImageSize(img)
        if not size or size.x <= 0 or size.y <= 0 or math.abs(size.x - size.y) < 1 then return uv0, uv1 end
        if size.x > size.y then
            local cut = (size.x - size.y) / (2 * size.x)
            return Vec2(cut, 0), Vec2(1 - cut, 1)
        end
        local cut = (size.y - size.x) / (2 * size.y)
        return Vec2(0, cut), Vec2(1, 1 - cut)
    end

    function Panel.portrait_row(panel, u, i, x, y, w, h, sc, face)
        local r = record(u)
        local live = r and alive(u)
        local selected = live and S.sel[index(u)]
        local b, hover = add_btn(panel, x, y, w, h)
        b.unit = live and u or nil
        local hp, loss, lethal, f = 0, 0
        if live then
            hp, loss, lethal, f = vitals(u, r)
        end
        local flash = 0
        if live and r.hurt then
            local age = S.now - r.hurt
            if age >= 0 and age < 0.32 then flash = 1 - age / 0.32 end
        end
        local ix, iy = x, y
        local img = portrait_image()
        Render.FilledRect(Vec2(ix, iy), Vec2(ix + face, iy + face), PAL.base, 2, flags)
        if img then
            local u0, u1 = portrait_uv(img)
            local tint = live and PAL.on or PAL.off
            if flash > 0 then tint = Color(255, Utils.rint(210 - 90 * flash), Utils.rint(210 - 90 * flash), 255) end
            Render.Image(img, Vec2(ix, iy), Vec2(face, face), tint, 2, flags, u0, u1, live and 0 or 0.9)
        end
        if flash > 0 then
            Render.FilledRect(
                Vec2(ix, iy),
                Vec2(ix + face, iy + face),
                Color(220, 36, 36, Utils.rint(150 * flash)),
                2,
                flags
            )
        end
        local border = selected and PAL.chosen_b or (hover and PAL.ink or PAL.border)
        if live and (lethal or hp - loss <= 30) then border = PAL.hp_low end
        Render.Rect(Vec2(ix, iy), Vec2(ix + face, iy + face), border, 2, flags, selected and 2 or 1)
        badge(
            ix + 10 * sc,
            iy + 10 * sc,
            tostring(i),
            PAL.badge_bg,
            i == 1 and PAL.gold or PAL.ink,
            math.max(8, Utils.rint(10 * sc))
        )
        local bar_y = iy + face + 2 * sc
        local mp = live and math.max(0, math.min(100, Unit.mp_pct(u))) or 0
        if live then
            health_meter(ix, bar_y, face, 6 * sc, hp, loss)
            draw_meter(ix, bar_y + 7 * sc, face, 4 * sc, mp, PAL.mana)
        else
            draw_meter(ix, bar_y, face, 6 * sc, 0, PAL.hp_low)
            draw_meter(ix, bar_y + 7 * sc, face, 4 * sc, 0, PAL.mana)
        end
        local left = ix + face + 6 * sc
        local right = x + w
        if not live then
            center(
                font_sm,
                math.max(8, Utils.rint(10 * sc)),
                string.format(L("mc_pro_dead"), Unit.respawn_rem(u, S.now)),
                (left + right) / 2,
                y + face / 2,
                PAL.hp_warn
            )
            return
        end
        local status, tint = Panel.tactical_state(u, r)
        local info, info_color
        if lethal then
            info, info_color = string.format(L("mc_wg_clock"), r.wg_lethal - S.now), PAL.hp_low
        elseif f then
            info = f.damage > 0 and string.format(L("mc_pro_hit"), Utils.rint(f.damage)) or L("mc_pro_control")
            info_color = PAL.hp_low
        end
        local size = math.max(8, Utils.rint(11 * sc))
        local small = math.max(7, Utils.rint(10 * sc))
        local end_x = right
        if info then
            end_x = right - tsize(font_sm, small, info).x
            Render.Text(font_sm, small, info, Vec2(end_x, y + 4 * sc), info_color)
            end_x = end_x - 4 * sc
        end
        local title = status
        if tsize(font_ui, size, title).x > end_x - left and r.dodge then title = L("mc_pro_dodge") end
        Render.Text(font_ui, size, title, Vec2(left, y + 3 * sc), tint)
        local icon_sz = Utils.rint(20 * sc)
        spell_icons(u, left, y + face - icon_sz - 2 * sc, icon_sz, sc)
        if hover then unit_hint(panel, u, i, status, f) end
    end

    function Panel.portrait_panel(screen)
        local n = #S.units
        if n == 0 then
            clear_hud(true)
            return
        end
        local slots = portrait_slots(screen, n, S.now)
        hide_native_portraits()
        local top = math.ceil(screen.y * 0.11)
        local bottom = math.floor(screen.y * 0.70)
        local sc = math.min(ui.hud_scale:Get() / 100, (screen.x - 12) / 200, (bottom - top - 8) / (28 + 92 * n))
        local face = slots[1] and slots[1].w and Utils.rint(slots[1].w) or Utils.rint(64 * sc)
        face = math.max(Utils.rint(52 * sc), math.min(face, Utils.rint(72 * sc)))
        local row_h = face + math.ceil(13 * sc)
        local row_w = face + Utils.rint(118 * sc)
        local gap = math.max(3, Utils.rint(5 * sc))
        local th = math.max(12, Utils.rint(20 * sc))
        local x = slots[1] and Utils.rint(slots[1].x) or Utils.rint(12 * sc)
        local y = slots[1] and Utils.rint(slots[1].y) or Utils.rint(140 * sc)
        local h = n * (row_h + gap) - gap + th + gap
        y = math.max(top, math.min(y, bottom - h))
        local panel = place_panel(screen, row_w, h, x, y)
        panel.tip, panel.tip_glyph = nil, nil
        for i, u in ipairs(S.units) do
            local top = panel.y + (i - 1) * (row_h + gap)
            Panel.portrait_row(panel, u, i, panel.x, top, row_w, row_h, sc, face)
        end
        toolbar(panel, panel.x, panel.y + n * (row_h + gap), row_w, th, sc, true)
        trim_buttons(panel)
        if panel.tip then draw_hud_tip(panel, screen, sc, panel.tip, panel.tip_glyph, PAL.ink) end
    end

    local function panel_draw(screen)
        local mode = ui.hud_layout:Get()
        if mode == K.HUD_DOTA then
            Panel.portrait_panel(screen)
            return
        end
        Panel.restore_portraits()
        if mode == K.HUD_PRO then
            Panel.tactical_panel(screen)
            return
        end
        local dock = mode == K.HUD_VERTICAL and ui.hud_dock:Get()
        local col = mode == 0
        local compact = mode == K.HUD_COMPACT
        local n = #S.units
        if n == 0 then
            S.hud.panel = nil
            return
        end
        local sc = ui.hud_scale:Get() / 100
        local slots, fixed_x, fixed_y
        if dock then
            slots = portrait_slots(screen, n, S.now)
            local limit = 2.4
            for i = 1, n do
                if not slots[i] then
                    dock = false
                    break
                end
                if i > 1 then limit = math.min(limit, (slots[i].cy - slots[i - 1].cy) / 39) end
            end
            if limit < 0.7 then dock = false end
            if dock then sc = math.min(limit, math.max(0.7, sc * screen.y / 1080)) end
        end
        sc = math.min(
            sc,
            (screen.x - 12) / (col and math.max(130, n * 55) or 200),
            (screen.y - 12) / (col and 70 or 25 + 39 * n)
        )
        local gap = math.max(2, Utils.rint(3 * sc))
        local rh = Utils.rint((compact and 21 or (col and 44 or 36)) * sc)
        local rw = Utils.rint((compact and 140 or (col and 52 or 200)) * sc)
        local th = math.max(12, Utils.rint(20 * sc))
        local w = col and math.max(Utils.rint(130 * sc), n * (rw + gap) - gap) or rw
        local h = th + gap + (col and rh or n * (rh + gap) - gap)
        if dock then
            fixed_x, fixed_y = Utils.rint(slots[1].right) + gap, Utils.rint(slots[1].cy - rh / 2) - th - gap
            h = Utils.rint(slots[n].cy + rh / 2) - fixed_y
        end
        local panel = place_panel(screen, w, h, fixed_x, fixed_y)
        local x, y = panel.x, panel.y
        panel.tip, panel.tip_glyph = nil, nil
        if not dock then Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), PAL.base, 4, flags) end
        toolbar(panel, x, y, w, th, sc, dock)
        for i, u in ipairs(S.units) do
            local left, top
            if dock then
                left = math.max(4, math.min(panel.max_x, Utils.rint(slots[i].right) + gap))
                top = math.max(4, math.min(screen.y - rh - 4, Utils.rint(slots[i].cy - rh / 2)))
            elseif col then
                left, top = x + (i - 1) * (rw + gap), y + th + gap
            else
                left, top = x, y + th + gap + (i - 1) * (rh + gap)
            end
            if left then
                card(panel, u, i, left, top, rw, rh, sc, col and "cols" or (compact and "compact" or "rows"))
            end
        end
        trim_buttons(panel)
        if panel.tip then draw_hud_tip(panel, screen, sc, panel.tip, panel.tip_glyph, PAL.ink) end
    end
    local function action_notices(screen)
        if not ui.hud_enable:Get() then return end
        local slots
        local panel = S.hud.panel
        local size = math.max(10, math.min(17, Utils.rint(12 * screen.y / 1080)))
        for i, u in ipairs(S.units) do
            local r = record(u)
            local note = r and r.notice
            if note and S.now < note.until_at then
                slots = slots or portrait_slots(screen, #S.units, S.now)
                local label = L(note.key)
                if note.value then label = string.format(label, note.value) end
                label = "#" .. i .. "  " .. label
                local extent = tsize(font_sm, size, label)
                local width, height = extent.x + 8, extent.y + 4
                local left, cy, opposite
                if slots[i] then
                    left, cy = slots[i].right + 4, slots[i].cy
                    if
                        panel
                        and cy + height / 2 > panel.y
                        and cy - height / 2 < panel.y + panel.height
                        and left < panel.x + panel.width
                        and left + width > panel.x
                    then
                        left = panel.x + panel.width + 4
                    end
                elseif panel then
                    if ui.hud_layout:Get() == 0 then
                        left = panel.x
                        cy = panel.y + panel.height + (height + 2) * (i - 0.5) + 3
                        if panel.y + panel.height + (height + 2) * #S.units + 3 > screen.y then
                            cy = panel.y - (height + 2) * (i - 0.5) - 3
                        end
                    else
                        for n = 1, panel.count do
                            local b = panel.btns[n]
                            if b.unit == u and b.action ~= "weakest" then
                                left, cy, opposite = b.x + b.w + 4, b.y + b.h / 2, b.x - width - 4
                                break
                            end
                        end
                    end
                end
                if left then
                    if opposite and left + width > screen.x - 4 then left = opposite end
                    left = math.max(4, math.min(left, screen.x - width - 4))
                    cy = math.max(4 + height / 2, math.min(cy, screen.y - height / 2 - 4))
                    badge(left + width / 2, cy, label, PAL.cover, PAL.hp_warn, size)
                end
            end
        end
    end
    function Panel.recording_spell(unit, name)
        local a = alive(unit) and NPC.GetAbility(unit, name)
        if not a or Ability.IsHidden(a) or Ability.GetLevel(a) < 1 then return "-", PAL.muted end
        if Ability.IsInAbilityPhase(a) or Ability.IsChannelling(a) then return L("mc_capture_cast"), PAL.gold end
        local cd = Ability.GetCooldown(a) or 0
        if cd > 0.05 then return string.format(L("mc_capture_cd"), cd), PAL.muted end
        if NPC.HasModifier(unit, K.MOD_DIG) then return "Dig", PAL.cyan end
        if NPC.HasModifier(unit, "modifier_meepo_fling_held") then return L("mc_capture_carried"), PAL.muted end
        if state(unit, M.MODIFIER_STATE_OUT_OF_GAME) then return L("mc_capture_out_of_game"), PAL.muted end
        if not commandable(unit) then return L("mc_capture_stun"), PAL.hp_low end
        if NPC.IsSilenced(unit) then return L("mc_capture_silence"), PAL.hp_low end
        if name == K.POOF then
            if state(unit, M.MODIFIER_STATE_ROOTED) then return L("mc_capture_root"), PAL.hp_low end
            if Ability.GetAltCastState(a) then return "Alt-Cast", PAL.hp_warn end
        end
        if NPC.GetMana(unit) < (Ability.GetManaCost(a) or 0) then return L("mc_capture_mp"), PAL.mana end
        if not Unit.can_cast(unit, a) then return "-", PAL.muted end
        return L("mc_capture_ready"), PAL.hp_ok
    end
    function Panel.recording_panel(screen)
        if not ui.capture:Get() or not ui.hud_enable:Get() or #S.units == 0 then return end
        local scale = math.min(screen.x / 680, math.max(0.7, math.min(1.35, screen.y / 1080)))
        local width, row = 640 * scale, 21 * scale
        local x, y = (screen.x - width) / 2, screen.y - 180 * scale - row * (#S.units + 2)
        local text_size = Utils.rint(13 * scale)
        local function label(text, col, line, color)
            Render.Text(font_sm, text_size, text, Vec2(x + col * scale, y + line * row + 3 * scale), color)
        end
        Render.FilledRect(Vec2(x, y), Vec2(x + width, y + row * (#S.units + 2)), PAL.base, 6, flags)
        label("Meepo", 12, 0, PAL.ink)
        label("HP", 72, 0, PAL.ink)
        label(L("mc_capture_net"), 129, 0, PAL.ink)
        label("Poof", 237, 0, PAL.ink)
        local net = S.capture_net
        if net and S.now < net.until_at then label(L(net.key), 345, 0, PAL.gold) end
        for i, u in ipairs(S.units) do
            local r = record(u)
            local team_hp = alive(u) and math.floor(Unit.hp_pct(u) + 0.5) or 0
            local net_text, net_color = Panel.recording_spell(u, K.NET)
            local poof_text, poof_color = Panel.recording_spell(u, K.POOF)
            Render.FilledRect(Vec2(x + 4, y + i * row), Vec2(x + width - 4, y + (i + 1) * row - 1), PAL.card, 3, flags)
            label("#" .. i, 12, i, Unit.is_anchor(u) and PAL.cyan or PAL.ink)
            label(team_hp .. "%", 72, i, team_hp > 35 and PAL.ink or PAL.hp_low)
            label(net_text, 129, i, net_color)
            label(poof_text, 237, i, poof_color)
            if r then
                local note = r.capture_event
                if not note or S.now >= note.until_at then note = r.notice end
                if not note or S.now >= note.until_at then note = r.capture_decision end
                if note and S.now < note.until_at then
                    local message = L(note.key)
                    if note.value then message = string.format(message, note.value) end
                    label(message, 345, i, PAL.hp_warn)
                elseif Unit.is_anchor(u) then
                    local anchor_key = absent(u) and "mc_capture_anchor_unavailable" or "mc_capture_anchor"
                    label(L(anchor_key), 345, i, absent(u) and PAL.hp_warn or PAL.cyan)
                elseif Unit.is_saving(u, S.now) then
                    local status = r.recover_hold
                            and not r.recover_hp
                            and r.save_until <= S.now
                            and not r.save_landing
                            and not r.carry
                            and "mc_capture_hold_combo"
                        or "mc_capture_healing"
                    label(L(status), 345, i, PAL.mana)
                end
            end
        end
    end
    local function overlays(screen)
        local target = S.target
        if targetable(target) then
            local p, vis = Render.WorldToScreen(pos(target))
            if vis then Render.Circle(p, 16, PAL.hp_low, 2.2) end
        end
        if not ui.combo_mana_warn:Get() or not ui.combo_spells:Get("poof") then return end
        local warning, tag = missing_mana()
        if not warning then return end
        local panel = S.hud.panel
        if panel and not panel.tip then draw_hud_tip(panel, screen, 1, warning, "\u{f071}", PAL.hp_warn) end
        target = targetable(target) and target or Combat.under_cursor()
        if target then
            local p, vis =
                Render.WorldToScreen(pos(target) + Vector(0, 0, (NPC.GetHealthBarOffset(target) or 160) + 45))
            if vis then badge(p.x, p.y, tag or warning, PAL.badge_bg, PAL.hp_warn, 10) end
        end
    end
    function DodgeStats.outline(z)
        if z.targeted or not z.origin then return end
        local color = z.warning and PAL.hp_warn or PAL.hp_low
        local origin = z.origin
        local impact = z.impact
        local center = origin
        if z.circle then
            local prev, shown
            for i = 0, 24 do
                local angle = math.pi * i / 12
                local p, ok = Render.WorldToScreen(
                    Vector(origin.x + z.width * math.cos(angle), origin.y + z.width * math.sin(angle), origin.z)
                )
                if ok and shown then Render.Line(prev, p, color, 2) end
                prev, shown = p, ok
            end
        else
            local from = z.min_range or 0
            if z.projectile then from = math.max(from, (S.now - z.release_at) * z.speed) end
            if from >= z.length then return end
            local mid = (from + z.length) * 0.5
            center = Vector(origin.x + mid * z.fx, origin.y + mid * z.fy, origin.z)
            impact = z.release_at + z.delay + (z.speed > 0 and mid / z.speed or 0)
            for side = -1, 1, 2 do
                local prev, shown
                for i = 0, 6 do
                    local t = from + (z.length - from) * i / 6
                    local w = side * (z.width + (z.end_width - z.width) * t / z.length)
                    local p, ok = Render.WorldToScreen(
                        Vector(origin.x + t * z.fx - w * z.fy, origin.y + t * z.fy + w * z.fx, origin.z)
                    )
                    if ok and shown then Render.Line(prev, p, color, 2) end
                    prev, shown = p, ok
                end
            end
        end
        local p, ok = Render.WorldToScreen(center)
        if ok then
            local suffix = z.warning and " ?" or (impact > S.now and string.format(" ~%.1f s", impact - S.now) or "")
            badge(p.x, p.y, z.label .. suffix, PAL.badge_bg, color, 12)
        end
    end

    function DodgeStats.draw(screen)
        if ui.dodger:Get() and ui.dx_zones:Get() then
            for i, z in ipairs(S.dodge_zones) do
                if i > 12 then break end
                DodgeStats.outline(z)
            end
        end
        local d = S.dx
        if not d or not ui.dx:Get() or not ui.dx_panel:Get() then return end
        local n = 0
        for i = d.total, math.max(1, d.total - 3), -1 do
            if S.now - d.events[(i - 1) % 64 + 1].at > 7 then break end
            n = n + 1
        end
        if n == 0 then return end
        local title = DodgeStats.summary(d)
        local width = tsize(font_sm, 13, title).x
        for j = 0, n - 1 do
            width = math.max(width, tsize(font_sm, 13, d.events[(d.total - j - 1) % 64 + 1].text).x)
        end
        local x, y = screen.x - width - 38, math.floor(screen.y * 0.24)
        local panel = S.hud.panel
        if
            panel
            and panel.x + panel.width > x - 12
            and panel.y < y + 28 + n * 19
            and panel.y + panel.height > y - 7
        then
            local above = panel.y - 39 - n * 19
            if above >= 68 then
                y = above
            elseif panel.y + panel.height + 57 + n * 19 < screen.y then
                y = panel.y + panel.height + 28
            else
                x = math.max(14, panel.x - width - 48)
            end
        end
        Render.FilledRect(Vec2(x - 10, y - 7), Vec2(x + width + 20, y + 21 + n * 19), PAL.base, 5, flags)
        Render.Text(font_sm, 13, title, Vec2(x, y), PAL.cyan)
        for j = 0, n - 1 do
            local e = d.events[(d.total - j - 1) % 64 + 1]
            local color = (e.key == "mc_dx_hit" or e.key == "mc_dx_dead") and PAL.hp_low or PAL.ink
            Render.Text(font_sm, 13, e.text, Vec2(x, y + 21 + j * 19), color)
        end
    end

    function Panel.smart_labels()
        if S.hud.panel and S.hud.panel.pro and not ui.pro_labels:Get() then return end
        local show_farm = ui.farm_enable:Get() and ui.smart_farm:Get() and ui.farm_est:Get() and not S.farm_suspended
        local show_damage = ui.smart:Get() and ui.incoming:Get()
        if not show_farm and not show_damage then return end
        for _, u in ipairs(S.units) do
            local r = record(u)
            local f = r and show_damage and r.forecast
            local status = r and show_farm and r.farm_status
            local lethal = r and show_damage and r.wg_lethal and r.wg_lethal > S.now
            if (lethal or f or status) and not absent(u) then
                local point, visible =
                    Render.WorldToScreen(pos(u) + Vector(0, 0, (NPC.GetHealthBarOffset(u) or 160) + 88))
                if visible then
                    if lethal then
                        badge(
                            point.x,
                            point.y,
                            string.format(L("mc_wg_clock"), r.wg_lethal - S.now),
                            PAL.danger_bg,
                            PAL.hp_low,
                            12
                        )
                    elseif f and f.damage > 0 then
                        badge(
                            point.x,
                            point.y,
                            string.format(L("mc_dmg_tag"), Utils.rint(f.damage), f.first),
                            PAL.danger_bg,
                            PAL.hp_warn,
                            12
                        )
                    elseif f and f.control < math.huge then
                        badge(
                            point.x,
                            point.y,
                            string.format(L("mc_control_tag"), f.control),
                            PAL.danger_bg,
                            PAL.hp_warn,
                            12
                        )
                    elseif status and not Unit.is_saving(u, S.now) then
                        local gold = r.farm_gold
                        if not gold and status == "mc_farm_camp_gold" then status = "mc_pro_farm" end
                        if not gold and status == "mc_farm_wave_gold" then status = "mc_pro_wave" end
                        local text = gold and string.format(L(status), gold) or L(status)
                        badge(point.x, point.y, text, PAL.badge_bg, gold and PAL.gold or PAL.cyan, 11)
                    end
                end
            end
        end
    end

    function Panel.save_status(screen)
        local panel = S.hud.panel
        if not panel or panel.tip or #S.units == 0 then return end
        local sc = ui.hud_scale:Get() / 100
        local size = math.max(10, Utils.rint(11 * sc))
        local pad = math.max(4, Utils.rint(5 * sc))
        local rows = {}
        local anchor = ui.anchor:Get() and ui.save_poof:Get() and #S.units >= 3
        local home = anchor and alive(S.anchor) and S.fountain and distance(pos(S.anchor), S.fountain) <= 410
        if anchor then
            rows[1] = L(home and "mc_anchor_home" or (alive(S.anchor) and "mc_anchor_return" or "mc_anchor_wait"))
        end
        if ui.farm_enable:Get() and ui.farm_rescue:Get() then rows[#rows + 1] = L("mc_farm_protected") end
        if ui.net_stats:Get() then
            local row = L("mc_net_summary")
            local max_width = math.min(screen.x - 4 * pad, math.max(panel.width, 175 * sc))
            for i = 1, #S.units do
                local stats = Settings.net_stats[i]
                local part = string.format("#%d %d/%d", i, stats and stats.hits or 0, stats and stats.orders or 0)
                if tsize(font_sm, size, row .. "   " .. part).x > max_width then
                    rows[#rows + 1], row = row, part
                else
                    row = row .. "   " .. part
                end
            end
            rows[#rows + 1] = row
        end
        if #rows == 0 then return end
        local width, line = 0, size + 4
        for _, row in ipairs(rows) do width = math.max(width, tsize(font_sm, size, row).x) end
        width = width + pad * 2
        local height = #rows * line + pad * 2
        local x = math.max(4, math.min(panel.x, screen.x - width - 4))
        local y = panel.y - height - pad
        if y < 4 or (x < screen.x * 0.16 and y < screen.y * 0.105) then y = panel.y + panel.height + pad end
        if y + height > screen.y - 4 or (x < screen.x * 0.16 and y + height > screen.y * 0.70 and panel.y < screen.y * 0.70) then
            x = panel.x + panel.width + pad
            if x + width > screen.x - 4 then x = math.max(4, panel.x - width - pad) end
            y = math.max(4, math.min(panel.y, screen.y - height - 4))
        end
        Render.FilledRect(Vec2(x,y), Vec2(x + width,y + height), PAL.base, 4, flags)
        for i, row in ipairs(rows) do
            local color = anchor and i == 1 and (home and PAL.hp_ok or PAL.hp_warn) or PAL.ink
            Render.Text(font_sm, size, row, Vec2(x + pad, y + pad + (i - 1) * line), color)
        end
    end
    local function render_frame()
        init_fonts()
        local screen = Render.ScreenSize()
        local key = ui.hud_scale:Get() * 10000 + screen.y
        if text_cache.scale ~= key or text_cache.count >= text_cache.limit then
            text_cache.scale, text_cache.sizes, text_cache.count = key, {}, 0
        end
        local hud_enabled = ui.hud_enable:Get() and not (ui.hide_menu:Get() and Menu.Opened())
        head_numbers()
        local hovered, mouse_x, mouse_y = camp_markers()
        if hud_enabled then
            panel_draw(screen)
            Panel.save_status(screen)
        else
            clear_hud(true)
        end
        Panel.draw_target_ring()
        overlays(screen)
        DodgeStats.draw(screen)
        Panel.smart_labels()
        action_notices(screen)
        Panel.recording_panel(screen)
        if performance.enabled then Panel.draw_performance(hud_enabled, screen) end
        if hovered then camp_details(hovered, mouse_x, mouse_y, screen) end
    end
    function script.OnDraw()
        if
            not ui.enable:Get()
            or not Engine.IsInGame()
            or not S.main
            or not Entity.IsEntity(S.main)
            or Heroes.GetLocal() ~= S.main
        then
            clear_hud()
            return
        end
        local clock = performance.clock
        local started = clock and clock()
        render_frame()
        if started then performance.record(performance.hud, started, clock()) end
    end
end

local function input_blocked() return Input.IsInputCaptured() or Menu.Opened() or Input.IsPopupOpen() end
do
    local function shift_down()
        return Input.IsKeyDown(Enum.ButtonCode.KEY_LSHIFT) or Input.IsKeyDown(Enum.ButtonCode.KEY_RSHIFT)
    end
    local function ctrl_down()
        return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL) or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL)
    end
    local function contains_point(b, x, y) return x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h end
    function script.OnKeyEvent(data)
        if not ui.updater.on_key(data) then return false end
        if not data then return true end
        if S.main and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and not input_blocked() then
            S.last_player_input = GameRules.GetGameTime()
        end
        if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
        if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and S.hud.swallow then
            local d = S.hud.drag
            S.hud.drag, S.hud.swallow = nil, false
            if d and ui.enable:Get() and ui.hud_enable:Get() and not input_blocked() then
                local x, y = Input.GetCursorPos()
                if x and y then
                    local sx = d.pro and ui.pro_x or ui.hud_x
                    local sy = d.pro and ui.pro_y or ui.hud_y
                    sx:Set(math.max(4, math.min(d.max_x, Utils.rint(x - d.dx))))
                    sy:Set(math.max(4, math.min(d.max_y, Utils.rint(y - d.dy))))
                end
            end
            return false
        end
        if
            not ui.enable:Get()
            or not Engine.IsInGame()
            or not S.main
            or Heroes.GetLocal() ~= S.main
            or input_blocked()
        then
            return true
        end
        if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or S.hud.swallow then return not S.hud.swallow end
        local x, y = Input.GetCursorPos()
        if not x or not y then return true end
        if not Panel.allow_click() then return true end
        local panel = ui.hud_enable:Get() and S.hud.panel
        if panel then
            for i = 1, panel.count do
                local b = panel.btns[i]
                if contains_point(b, x, y) then
                    if b.grip then
                        S.hud.drag = {
                            dx = x - panel.x,
                            dy = y - panel.y,
                            max_x = panel.max_x,
                            max_y = panel.max_y,
                            pro = panel.pro,
                        }
                    elseif b.unit then
                        select_units({ b.unit }, shift_down())
                    elseif b.action == "all" then
                        local group = {}
                        for _, u in ipairs(S.units) do
                            if not Unit.is_anchor(u) then group[#group + 1] = u end
                        end
                        select_units(group, false)
                    elseif b.action == "layout" then
                        ui.hud_layout:Set((ui.hud_layout:Get() + 1) % #K.HUD_LAYOUTS)
                    elseif b.action == "farm" then
                        ui.farm_enable:Set(not ui.farm_enable:Get())
                    elseif b.action == "anchor" then
                        ui.anchor:Set(not ui.anchor:Get())
                    else
                        return true
                    end
                    S.hud.swallow = true
                    return false
                end
            end
        end
        if ui.farm_enable:Get() and ui.farm_markers:Get() then
            for _, b in ipairs(S.camp_btns) do
                if contains_point(b, x, y) then
                    S.farm_disabled_camps[b.cid] = not S.farm_disabled_camps[b.cid] or nil
                    S.next_farm = -math.huge
                    S.hud.swallow = true
                    return false
                end
            end
        end
        return true
    end
    local function manual(u, steering, move_point)
        if not u or not Entity.IsEntity(u) then return end
        if S.cb then
            local id = index(u)
            if steering and S.cb.tasks[id] and S.cb_key:IsDown() then return end
            Block.cancel(id)
        end
        local r = record(u)
        if not r then return end
        local now = GameRules.GetGameTime()
        if ui.combo_key:IsDown() then
            r.combo_override, S.has_combo_override = now + 0.55, true
            if S.fling_pair and (u == S.fling_pair.carrier or u == S.fling_pair.ally) then S.fling_pair = nil end
        end
        if S.blink then
            if u == S.blink.caster then
                S.blink.interrupted = true
            elseif r.precast == S.blink then
                for i = #S.blink.poofs, 1, -1 do
                    if S.blink.poofs[i].u == u then
                        table.remove(S.blink.poofs, i)
                        break
                    end
                end
                if #S.blink.poofs == 0 then
                    S.blink.interrupted = true
                elseif not S.blink.sent then
                    Combat.recalc_blink_plan(S.blink)
                end
            end
        end
        Farm.release_guard(r)
        if r.carry and r.carry.carrier == u then r.carry.manual_until = now + 0.55 end
        r.hex_recovery, r.dig_rejoin = nil, nil
        r.post_shard, r.post_move, r.hex_escape, r.silence_retry, r.poof_watch = nil, nil, nil, nil, nil
        r.manual = now + ui.manual_seconds:Get()
        r.manual_home = move_point and S.fountain and distance(move_point, S.fountain) <= 750
            and Unit.hp_pct(u) < 85 or nil
        r.manual_dodge_until = now + 0.35
        if r.dodge and r.dodge.action == "move" then
            r.dodge, r.dodge_respite = nil, nil
        end
        r.healing = nil
        r.fountain_return = nil
        r.escape_cast, r.shard_retry_until, r.escape_interrupted, r.combo_retry = nil, nil, nil, nil
        r.combat_poof = nil
        r.stack, r.travel, r.last_order, r.precast = nil, nil, nil, nil
        r.farm_status, r.farm_rate, r.wave_pos, r.unblock_until = nil, nil, nil, nil
        S.farm_assign[index(u)] = nil
    end
    function Dodge.cosmic_source(origin, now)
        local match
        for _, hero in ipairs(Heroes.GetAll() or EMPTY) do
            if Entity.IsEntity(hero) and NPC.GetUnitName(hero) == "npc_dota_hero_bex" then
                local a = NPC.GetAbility(hero, "bex_cosmic_horrors")
                local zone = a and S.dodge_casts and S.dodge_casts[a]
                local recent = zone and math.abs(now - zone.release_at) <= 0.20
                local nearby = origin and ((recent and distance(origin, zone.cast_origin or zone.origin) <= 160)
                    or (not Entity.IsDormant(hero) and distance(origin, pos(hero)) <= 160))
                if nearby or (not origin and recent) then
                    if match or Entity.GetTeamNum(hero) == Entity.GetTeamNum(S.main) then return end
                    match = hero
                elseif not origin and Entity.GetTeamNum(hero) == Entity.GetTeamNum(S.main) then
                    return
                end
            end
        end
        return match
    end
    function script.OnProjectileLoc(d)
        if not d or d.isAttack or not d.targetLoc or not S.main or not ui.enable:Get() or not ui.dodger:Get() then
            return
        end
        local effect = Dodge.effect_name(d)
        local identified = effect:lower():find("cosmic_horrors", 1, true)
        local enemy = d.source
        if not enemy and identified then enemy = Dodge.cosmic_source(d.sourceLoc, GameRules.GetGameTime()) end
        if
            not enemy
            or not Entity.IsEntity(enemy)
            or not Entity.IsNPC(enemy)
            or NPC.GetUnitName(enemy) ~= "npc_dota_hero_bex"
            or Entity.GetTeamNum(enemy) == Entity.GetTeamNum(S.main)
        then
            return
        end
        local a = NPC.GetAbility(enemy, "bex_cosmic_horrors")
        if not a then return end
        local now = GameRules.GetGameTime()
        local zone = S.dodge_casts and S.dodge_casts[a]
        if not zone and identified and not (S.dodge_launched and S.dodge_launched[a]) then
            zone = Dodge.zone(a, enemy, Dodge.cosmic_rule, now)
            if not zone then return end
            local forward = Entity.GetRotation(enemy):GetForward()
            zone.origin, zone.fx, zone.fy = d.sourceLoc or pos(enemy), forward.x, forward.y
        end
        if
            not zone
            or not zone.ground_aim
            or zone.projectile_aim
            or (not identified and math.abs(now - zone.release_at) > 0.20)
        then
            return
        end
        local point = d.targetLoc
        local origin = zone.cast_origin or zone.origin
        local dx, dy = point.x - origin.x, point.y - origin.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if
            not identified
            and (dist < zone.min_range - 32 or dist > zone.length + 32 or dx * zone.fx + dy * zone.fy < dist * 0.88)
        then
            return
        end
        if ui.dx:Get() and DodgeStats.allowed(zone.name) then
            DodgeStats.add(
                nil,
                "mc_dx_cosmic",
                zone.name,
                string.format("x=%.0f y=%.0f delay=%.2f", point.x, point.y, zone.delay)
            )
        end
        S.dodge_casts = S.dodge_casts or {}
        S.dodge_casts[a] = zone
        if not zone.circle or distance(zone.origin, point) > 1 then
            zone.aim_revision = (zone.aim_revision or 0) + 1
        end
        zone.cast_origin = origin
        zone.circle, zone.released, zone.origin, zone.release_at = true, true, point, now
        zone.projectile_aim = true
        zone.impact, zone.expires = now + zone.delay, now + zone.delay + zone.linger
        S.dodge_launched = S.dodge_launched or {}
        S.dodge_launched[a] = zone.expires
        if ui.rescue_trace:Get() then
            Log.Write(string.format("[OpenAI Five] Cosmic projectile=%s x=%.0f y=%.0f", effect, point.x, point.y))
        end
    end

    function script.OnProjectile(d)
        if not d or not S.main or not d.target or not Entity.IsEntity(d.target) then return end
        if d.isAttack then
            Forecast.track_projectile(d, record(d.target))
            return
        end
        local pending = S.linken_pending[index(d.target)]
        if
            pending
            and pending.unit == d.target
            and pending.caster == d.source
            and pending.ability == d.ability
            and pending.expires >= S.now
            and d.moveSpeed
            and d.moveSpeed > 0
            and alive(d.source)
        then
            pending.expires =
                math.max(pending.expires, S.now + distance(pos(d.source), pos(d.target)) / d.moveSpeed + 0.25)
        end
        Forecast.track_projectile(d, record(d.target))
    end
    function script.OnLinearProjectileCreate(d)
        if
            not d
            or not ui.enable:Get()
            or not ui.dodger:Get()
            or not S.main
            or not d.handle
            or not d.source
            or not Entity.IsEntity(d.source)
            or not Entity.IsNPC(d.source)
            or Entity.GetTeamNum(d.source) == Entity.GetTeamNum(S.main)
            or not d.origin
            or not d.velocity
        then
            return
        end
        local rule = Dodge.linear_rules[Dodge.effect_name(d)]
        local a = rule and NPC.GetAbility(d.source, rule.name)
        if not a then return end
        local vx, vy = d.velocity.x, d.velocity.y
        local speed = math.sqrt(vx * vx + vy * vy)
        if speed < 50 then return end
        local now = GameRules.GetGameTime()
        local length = d.distance and d.distance > 0 and d.distance or nil
        local zone = Dodge.zone(a, d.source, rule, now, length)
        if not zone then return end
        zone.origin, zone.fx, zone.fy, zone.speed = d.origin, vx / speed, vy / speed, speed
        zone.projectile, zone.expires = true, now + zone.length / speed + zone.linger
        S.dodge_projectiles = S.dodge_projectiles or {}
        S.dodge_projectiles[d.handle] = zone
        S.dodge_launched = S.dodge_launched or {}
        S.dodge_launched[a] = now + 0.25
        if S.dodge_casts then S.dodge_casts[a] = nil end
        trace_combo_spell("Dodge", "tracked:" .. rule.name, string.format(" speed=%.0f range=%.0f", speed, zone.length))
    end
    function script.OnLinearProjectileDestroy(d)
        if S.dodge_projectiles and d and d.handle then S.dodge_projectiles[d.handle] = nil end
    end
    function Dodge.particle_ability(entity, rule)
        if entity and Entity.IsEntity(entity) and Entity.IsNPC(entity) then return NPC.GetAbility(entity, rule.name) end
    end
    function Dodge.particle_source(particle)
        if particle.ability and Entity.IsEntity(particle.ability) then
            local owner = Ability.GetOwner(particle.ability)
            local spread = particle.rule.spread and special(particle.ability, particle.rule.spread) or 0
            if
                owner
                and Entity.IsEntity(owner)
                and distance(particle.center, pos(owner)) <= reach(owner, particle.ability) + spread + 160
            then
                return particle.ability
            end
        end
        local best, score
        for a, zone in pairs(S.dodge_casts or EMPTY) do
            local timing = math.abs(particle.created - zone.release_at)
            if
                zone.name == particle.rule.name
                and Entity.IsEntity(a)
                and timing <= (particle.rule.trap and 1.5 or 0.30)
            then
                local x, y = particle.center.x - zone.origin.x, particle.center.y - zone.origin.y
                local along, across = x * zone.fx + y * zone.fy, math.abs(x * zone.fy - y * zone.fx)
                local spread = particle.rule.spread and special(a, particle.rule.spread) or 0
                if along >= -80 - spread and along <= zone.length + spread + 100 and across <= spread + 155 then
                    local quality = across + 300 * timing
                    if not best or quality < score then
                        best, score = a, quality
                    end
                end
            end
        end
        return best
    end
    function Dodge.circle_radius(particle, base)
        local radius = particle.radius
        return radius and radius >= base * 0.75 and radius <= base * 2 and radius or base
    end
    function Dodge.set_circle(particle)
        local a = Dodge.particle_source(particle)
        if not a or not Entity.IsEntity(a) then return end
        local rule = particle.rule
        if rule.ground_aim then
            local zone = S.dodge_casts and S.dodge_casts[a]
            if zone and zone.projectile_aim then return end
            if not zone then
                local owner = Ability.GetOwner(a)
                if not owner or not Entity.IsEntity(owner) then return end
                zone = Dodge.zone(a, owner, rule, particle.created)
                if not zone then return end
                local forward = Entity.GetRotation(owner):GetForward()
                zone.origin, zone.fx, zone.fy = pos(owner), forward.x, forward.y
            end
            if not zone.circle then
                zone.cast_origin, zone.release_at = zone.origin, particle.created
                zone.circle, zone.released = true, true
                zone.impact = zone.release_at + zone.delay
                zone.expires = zone.impact + zone.linger
            end
            if GameRules.GetGameTime() >= zone.expires then return end
            if zone.origin ~= particle.center then
                zone.origin, zone.aim_revision = particle.center, (zone.aim_revision or 0) + 1
            end
            S.dodge_casts = S.dodge_casts or {}
            S.dodge_launched = S.dodge_launched or {}
            S.dodge_casts[a], S.dodge_launched[a] = zone, zone.expires
            particle.aim_zone = zone
            return
        end
        local radius = special(a, rule.width)
        local delay = rule.delay and special(a, rule.delay) or 0
        if radius <= 0 then radius = rule.fallback_width or 0 end
        if delay <= 0 then delay = rule.fallback_delay end
        if radius <= 0 or not delay then return end
        local impact = particle.created + delay
        local linger = rule.trap and special(a, rule.trap) or rule.linger and special(a, rule.linger) or 0.14
        if linger <= 0 then linger = 0.14 end
        if GameRules.GetGameTime() >= impact + linger then return end
        particle.zone = {
            name = rule.name,
            label = rule.label,
            origin = particle.center,
            circle = true,
            width = rule.trap and radius or Dodge.circle_radius(particle, radius),
            base_width = radius,
            impact = impact,
            linger = linger,
            expires = impact + linger,
            trap = rule.trap,
            disable = rule.disable,
            damage = rule.damage and special(a, rule.damage) or 0,
        }
        if not rule.trap then
            S.dodge_launched = S.dodge_launched or {}
            S.dodge_launched[a] = particle.zone.expires
            if S.dodge_casts then S.dodge_casts[a] = nil end
        end
        trace_combo_spell(
            "Dodge",
            "tracked:" .. rule.name,
            string.format(" x=%.0f y=%.0f", particle.center.x, particle.center.y)
        )
    end
    function script.OnParticleCreate(d)
        if not d or not ui.enable:Get() or not ui.dodger:Get() or not S.main or not d.index then return end
        local rule = Dodge.particle_rules[Dodge.effect_name(d)]
        if not rule then return end
        local a = Dodge.particle_ability(d.entityForModifiers, rule) or Dodge.particle_ability(d.entity, rule)
        local owner = a and Ability.GetOwner(a)
        if owner and Entity.IsEntity(owner) and Entity.GetTeamNum(owner) == Entity.GetTeamNum(S.main) then return end
        S.dodge_particles = S.dodge_particles or {}
        S.dodge_particles[d.index] = { rule = rule, ability = a, created = GameRules.GetGameTime() }
    end
    function script.OnParticleUpdate(d)
        local particle = d and S.dodge_particles and S.dodge_particles[d.index]
        if not particle or not d.position then return end
        if d.controlPoint == 0 then
            particle.center = d.position
            if particle.aim_zone then
                local zone = particle.aim_zone
                if not zone.projectile_aim and distance(zone.origin, d.position) > 1 then
                    zone.origin, zone.aim_revision = d.position, (zone.aim_revision or 0) + 1
                end
            elseif particle.zone then
                particle.zone.origin = d.position
            else
                Dodge.set_circle(particle)
            end
        elseif d.controlPoint == 1 then
            particle.radius = d.position.x
        end
        local zone = particle.zone
        if zone and not zone.trap then zone.width = Dodge.circle_radius(particle, zone.base_width) end
    end
    script.OnParticleUpdateFallback = script.OnParticleUpdate
    function script.OnParticleDestroy(d)
        local particle = d and S.dodge_particles and S.dodge_particles[d.index]
        if particle and (not particle.zone or particle.zone.trap) then S.dodge_particles[d.index] = nil end
    end
    function script.OnModifierUpdate(u, modifier)
        if S.main and u and modifier and Entity.IsEntity(u) then Orders.net_hit(u, modifier, true) end
    end
    function script.OnModifierCreate(u, modifier)
        if S.main and u and modifier and Entity.IsEntity(u) then Orders.net_hit(u, modifier) end
        if S.wg_audit and modifier then
            local r = record(u)
            if r and Modifier.GetName(modifier) == K.MOD_DIG then
                local elapsed = r.dig_issued and GlobalVars.GetCurTime() - r.dig_issued
                r.dig_issued = nil
                Windguild.event(
                    r,
                    "dig_active",
                    elapsed and elapsed >= 0 and elapsed <= 1 and string.format("latency_ms=%.0f", elapsed * 1000)
                        or "latency_ms=unknown"
                )
            end
        end
        if S.main and modifier and ui.rescue_trace:Get() then Trace.rescue_modifier(u, modifier) end
    end
    function script.OnEntityHurt(d)
        if not d or not S.main then return end
        if d.source and d.target and (d.damage or 0) > 0 then
            local defender, attacker = record(d.target), record(d.source)
            local r, enemy = defender or attacker, defender and d.source or d.target
            if r and Entity.IsEntity(enemy) and Entity.IsNPC(enemy) and NPC.IsHero(enemy)
                and Entity.GetTeamNum(enemy) ~= Entity.GetTeamNum(S.main) then
                if defender and r.auto_farm then
                    r.farm_hit = GameRules.GetGameTime()
                    if S.now >= (r.ambush_after or -math.huge) then
                        Farm.mark_ambush(pos(d.target))
                        r.ambush_after = S.now + 5
                    end
                end
                r.fight_until = GameRules.GetGameTime() + 3
            end
        end
        if ui.dx:Get() then DodgeStats.hit(d, false) end
        if ui.rescue_trace:Get() then Trace.rescue_hit(d, false) end
        if
            not ui.capture:Get()
            or not d.ability
            or not Entity.IsEntity(d.ability)
            or not Entity.IsAbility(d.ability)
            or Ability.GetName(d.ability) ~= "lina_laguna_blade"
        then
            return
        end
        local r = record(d.target)
        if not r then return end
        local ethereal = NPC.GetModifier(d.target, "modifier_item_ethereal_blade_ethereal")
        local caster = ethereal and Modifier.GetCaster(ethereal)
        local damage = math.floor((d.damage or 0) + 0.5)
        local key = ethereal and "mc_capture_laguna_ether" or "mc_capture_laguna"
        if caster and Entity.IsEntity(caster) then
            key = Entity.GetTeamNum(caster) == Entity.GetTeamNum(d.target) and "mc_capture_laguna_ally_ether"
                or "mc_capture_laguna_enemy_ether"
        end
        r.capture_event = {
            key = key,
            value = damage,
            until_at = S.now + 3,
        }
        trace_combo_spell("Laguna", key, string.format(" meepo=%d damage=%d", index(d.target), damage))
    end
    function script.OnEntityKilled(d)
        if S.main and d and ui.dx:Get() then DodgeStats.hit(d, true) end
        if S.main and d and ui.rescue_trace:Get() then Trace.rescue_hit(d, true) end
    end
    local function yield_external(u, ability, now)
        local r = record(u)
        if not r then return end
        local duration = ability and math.max(0.24, (Ability.GetCastPoint(ability, true) or 0) + 0.18) or 0.42
        Farm.release_guard(r)
        r.external_until = math.max(r.external_until or -math.huge, now + duration)
        r.combat_poof, r.precast, r.last_order, r.combo_retry = nil, nil, nil, nil
        if S.blink and S.blink.caster == u then S.blink.interrupted = true end
        if S.fling_pair and (S.fling_pair.carrier == u or S.fling_pair.ally == u) then S.fling_pair = nil end
        if r.carry and r.carry.mode == "combo" then r.carry.mode = "save" end
    end
    local group_move = {
        [order.DOTA_UNIT_ORDER_MOVE_TO_POSITION] = true,
        [order.DOTA_UNIT_ORDER_MOVE_TO_TARGET] = true,
        [order.DOTA_UNIT_ORDER_ATTACK_MOVE] = true,
        [order.DOTA_UNIT_ORDER_ATTACK_TARGET] = true,
        [order.DOTA_UNIT_ORDER_STOP] = true,
        [order.DOTA_UNIT_ORDER_HOLD_POSITION] = true,
        [order.DOTA_UNIT_ORDER_PATROL] = true,
        [order.DOTA_UNIT_ORDER_PICKUP_RUNE] = true,
        [order.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION] = true,
        [order.DOTA_UNIT_ORDER_MOVE_RELATIVE] = true,
    }
    function Orders.note_cast_order(d, manual)
        if
            not ui.cast_guard:Get()
            or not d
            or not d.ability
            or not Entity.IsEntity(d.ability)
            or not Entity.IsAbility(d.ability)
        then
            return
        end
        if
            d.order ~= order.DOTA_UNIT_ORDER_CAST_TARGET
            and d.order ~= order.DOTA_UNIT_ORDER_CAST_POSITION
            and d.order ~= order.DOTA_UNIT_ORDER_CAST_NO_TARGET
        then
            return
        end
        local owner = Ability.GetOwner(d.ability)
        local r = owner and record(owner)
        if not r then return end
        local target = d.target
        if target and (not Entity.IsEntity(target) or not Entity.IsNPC(target)) then target = nil end
        if Ability.GetName(d.ability) == K.NET and d.position then
            local intent = r.net_intent
            r.net_intent = nil
            target = nil
            if not manual and intent and intent.ability == d.ability and intent.tag == d.identifier
                and GameRules.GetGameTime() <= intent.expires and distance(intent.point, d.position) <= 8 then
                if intent.target and Entity.IsEntity(intent.target) then target = intent.target end
            elseif manual or (d.identifier ~= "mcl_cursor_net" and d.identifier ~= "mcl_spread_net") then
                local nearest, illusion, illusion_distance = 420, nil, 420
                for _, entry in ipairs(S.enemies) do
                    local gap = distance(entry.pos, d.position)
                    if gap <= nearest and targetable(entry.u) then
                        if entry.real or manual then
                            target, nearest = entry.u, gap
                        elseif gap <= illusion_distance then
                            illusion, illusion_distance = entry.u, gap
                        end
                    end
                end
                target = target or illusion
            end
        end
        r.cast_guard = {
            ability = d.ability,
            target = target,
            start_pos = target and pos(target) or d.position,
            manual = manual,
            started = GameRules.GetGameTime(),
            linken = target and NPC.IsLinkensProtected(target) or false,
        }
    end
    function Orders.cast_reflected(target)
        return NPC.HasModifier(target, "modifier_item_lotus_orb_active")
            or NPC.HasModifier(target, "modifier_antimage_counterspell")
            or NPC.HasModifier(target, "modifier_antimage_counterspell_ally")
            or NPC.HasModifier(target, "modifier_item_mirror_shield")
    end
    function Orders.cast_should_cancel(u, watch)
        local ability = watch.ability
        local name = Ability.GetName(ability)
        if name == K.DIG or name == K.TP or name == K.CARRY or name == K.FLING then return false end
        if name == K.POOF then
            local dest = watch.target
            if dest and record(dest) and absent(dest) then return true end
            local r = record(u)
            if not watch.manual and r and r.combat_poof and r.combat_poof.ability == ability then return false end
            if (not dest or dest == u) and S.target and not alive(S.target) then return true end
            return false
        end
        local target = watch.target
        if not target or not Entity.IsEntity(target) or not Entity.IsNPC(target) then return false end
        if Entity.GetTeamNum(target) == Entity.GetTeamNum(S.main) then return false end
        if not alive(target) or Entity.IsDormant(target) or not NPC.IsVisible(target) then return true end
        if state(target, M.MODIFIER_STATE_INVULNERABLE) or state(target, M.MODIFIER_STATE_OUT_OF_GAME) then
            return true
        end
        if immune(target) and Ability.GetImmunityType(ability) ~= Enum.ImmunityTypes.SPELL_IMMUNITY_ENEMIES_YES then
            return true
        end
        if watch.start_pos and distance(pos(target), watch.start_pos) >= 450 then return true end
        if name == K.NET then return false end
        if Orders.cast_reflected(target) or (NPC.IsLinkensProtected(target) and not watch.linken) then return true end
        if distance(pos(u), pos(target)) > reach(u, ability) + 90 then return true end
        return false
    end
    function Orders.run_cast_guard()
        if not ui.cast_guard:Get() or not S.main then return end
        for _, u in ipairs(S.units) do
            local r = record(u)
            local watch = r and r.cast_guard
            if watch and watch.ability and Entity.IsEntity(watch.ability) then
                if not alive(u) then
                    r.cast_guard = nil
                elseif Ability.IsInAbilityPhase(watch.ability) then
                    if
                        (not watch.manual or ui.cast_guard_manual:Get())
                        and Orders.cast_should_cancel(u, watch)
                        and issue(u, order.DOTA_UNIT_ORDER_STOP, nil, nil, nil, "mcl_cast_guard")
                    then
                        if watch.target and Ability.GetName(watch.ability) == K.NET then
                            local pending = S.net_flights[index(watch.target)]
                            if pending and pending.target == watch.target and pending.skill == watch.ability and not pending.hit then
                                pending.cancelled = true
                            end
                        end
                        r.cast_guard, r.combat_poof = nil, nil
                        r.until_at = S.now + 0.04
                        if ui.order_trace:Get() then
                            trace_combo_spell("Cast", "cancelled", string.format(" meepo=%d", index(u)))
                        end
                    end
                elseif GameRules.GetGameTime() > watch.started + 0.40 then
                    r.cast_guard = nil
                end
            elseif watch then
                r.cast_guard = nil
            end
        end
    end

    function script.OnPrepareUnitOrders(d)
        if
            not d
            or not ui.enable:Get()
            or not Engine.IsInGame()
            or not S.main
            or (d.player and d.player ~= S.player)
        then
            return true
        end
        local identifier = tostring(d.identifier or "")
        Orders.note_cast_order(d, identifier:sub(1, 4) ~= "mcl_")
        if identifier:sub(1, 4) == "mcl_" then return true end
        local synergy = ui.synergy:Get()
        local now = GameRules.GetGameTime()
        local casting = d.order == order.DOTA_UNIT_ORDER_CAST_POSITION
            or d.order == order.DOTA_UNIT_ORDER_CAST_TARGET
            or d.order == order.DOTA_UNIT_ORDER_CAST_NO_TARGET
        if not group_move[d.order] and not casting then return true end
        local ability = casting
                and d.ability
                and Entity.IsEntity(d.ability)
                and Entity.IsAbility(d.ability)
                and d.ability
            or nil
        local ability_name = ability and Ability.GetName(ability)
        if ability_name == K.TP and not d.queue then
            local point = d.order == order.DOTA_UNIT_ORDER_CAST_POSITION and not d.target and d.position or nil
            Orders.remember_teleport(record(Ability.GetOwner(ability)), ability, point, now)
        end
        if not synergy and identifier ~= "" then return true end
        local held_move = group_move[d.order] and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE2)
        local external = synergy
            and (identifier ~= "" or (not held_move and now - (S.last_player_input or -math.huge) > 0.32))
        local selected = d.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_SELECTED_UNITS
        local unified = not external and ctrl_down()
        local affected, seen = {}, {}
        local function add(u)
            if not u or not Entity.IsEntity(u) then return end
            local id = index(u)
            if not seen[id] then
                seen[id], affected[#affected + 1] = true, u
            end
        end
        if ability_name == K.POOF and S.anchor and d.target == S.anchor and record(Ability.GetOwner(ability)) then
            S.anchor_arrival = math.max(S.anchor_arrival or -math.huge, now + poof_time(ability) + 0.2)
        end
        if ability and not unified then
            add(Ability.GetOwner(ability))
        elseif selected or unified then
            for _, u in ipairs(Player.GetSelectedUnits(S.player) or EMPTY) do
                add(u)
            end
        elseif d.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_HERO_ONLY then
            add(S.main)
        else
            add(d.npc)
        end
        if external then
            for _, u in ipairs(affected) do
                yield_external(u, ability, now)
                local r = record(u)
                if r then
                    trace_order(
                        u,
                        identifier ~= "" and "external_tagged" or "external_inferred",
                        d.order,
                        ability,
                        identifier,
                        r.external_until,
                        d.target,
                        d.position
                    )
                end
            end
            return true
        end
        if unified then
            local own = false
            for _, u in ipairs(affected) do
                if record(u) then
                    own = true
                    break
                end
            end
            if not own then return true end
            for _, u in ipairs(S.units) do
                add(u)
            end
        end
        local keep_anchor = ui.anchor:Get() and alive(S.anchor) and seen[index(S.anchor)]
        local repeat_attack = #affected > 1 and not d.queue and d.order == order.DOTA_UNIT_ORDER_ATTACK_TARGET
            and d.target and d.target == S.target and ui.combo_key:IsDown()
        local skip
        local manual_move = d.order == order.DOTA_UNIT_ORDER_MOVE_TO_POSITION and not d.queue
        for _, u in ipairs(affected) do
            local r = repeat_attack and record(u)
            if (keep_anchor and group_move[d.order] and u == S.anchor)
                or (r and alive(u) and (r.carry or r.combat_poof or r.precast
                    or (S.blink and S.blink.caster == u) or busy(u))) then
                skip = skip or {}
                skip[u] = true
            else
                manual(u, held_move and manual_move, manual_move and d.position)
                trace_order(u, "manual_inferred", d.order, ability, nil, nil, d.target, d.position)
            end
        end
        if not keep_anchor and not skip then return true end
        if group_move[d.order] then
            for _, u in ipairs(affected) do
                if not (skip and skip[u]) and alive(u) then
                    Player.PrepareUnitOrders(
                        S.player,
                        d.order,
                        d.target,
                        d.position or Vector(0, 0, 0),
                        nil,
                        passed,
                        u,
                        d.queue == true,
                        false,
                        false,
                        true,
                        "mcl_keep_anchor",
                        false
                    )
                end
            end
            return false
        end
        if ability_name == K.POOF then
            if unified then
                for _, u in ipairs(S.units) do
                    if u ~= S.anchor and not absent(u) then
                        local a = NPC.GetAbility(u, K.POOF)
                        if
                            castable(u, a)
                            and not Ability.GetAltCastState(a)
                            and not state(u, M.MODIFIER_STATE_ROOTED)
                        then
                            Player.PrepareUnitOrders(
                                S.player,
                                d.order,
                                d.target,
                                d.position or Vector(0, 0, 0),
                                a,
                                passed,
                                u,
                                d.queue == true,
                                false,
                                false,
                                true,
                                "mcl_anchor_poof",
                                false
                            )
                            if ui.rescue_trace:Get() then
                                Trace.rescue_order(
                                    u,
                                    "manual_reissued",
                                    d.order,
                                    K.POOF,
                                    "mcl_anchor_poof",
                                    d.target,
                                    d.position
                                )
                            end
                        end
                    end
                end
                return false
            end
            if Ability.GetOwner(d.ability) == S.anchor then return false end
        end
        return true
    end
end

local function local_meepo()
    if not ui.enable:Get() or not Engine.IsInGame() then return end
    local hero, player = Heroes.GetLocal(), Players.GetLocal()
    if not hero or not player or not Entity.IsEntity(hero) or NPC.GetUnitName(hero) ~= "npc_dota_hero_meepo" then
        return
    end
    local owner = Player.GetPlayerID(player)
    if not owner or owner < 0 or Hero.GetPlayerID(hero) ~= owner or Player.GetAssignedHero(player) ~= hero then
        return
    end
    return hero, player
end

function Settings.read(spec)
    local convar = ConVar.Find(spec.name)
    if not convar then return end
    if spec.kind == "bool" then return ConVar.GetBool(convar) end
    return ConVar.GetInt(convar)
end
function Settings.write(spec, value)
    local convar = ConVar.Find(spec.name)
    if not convar or value == nil then return end
    if spec.kind == "bool" then
        ConVar.SetBool(convar, value)
    else
        ConVar.SetInt(convar, value)
    end
end
function Settings.load(storage)
    local branch = storage.dota_restore
    if branch == nil then return {} end
    if type(branch) ~= "userdata" or type(branch.to_table) ~= "function" then return end
    local saved = branch:to_table()
    if type(saved) ~= "table" then return end
    for _, spec in ipairs(K.MEEPO_DOTA) do
        local value = saved[spec.name]
        if value ~= nil then
            if spec.kind == "bool" and type(value) ~= "boolean" then return end
            if spec.kind == "int" and (type(value) ~= "number" or not math.tointeger(value)) then return end
        end
    end
    return saved
end
function Settings.restore()
    if not Settings.saved then return end
    local storage = Utils.storage()
    if not storage then return end
    local pending, changed = false, false
    for _, spec in ipairs(K.MEEPO_DOTA) do
        local original = Settings.saved[spec.name]
        if original ~= nil then
            local current = Settings.read(spec)
            if current == spec.value and current ~= original then
                Settings.write(spec, original)
                current = Settings.read(spec)
            end
            if current == nil or (current == spec.value and current ~= original) then
                pending = true
            else
                Settings.saved[spec.name] = nil
                changed = true
            end
        end
    end
    if pending then
        if changed then storage.dota_restore = Settings.saved end
        Settings.restore_retry = os.time() + 1
    else
        storage.dota_restore = nil
        Settings.saved, Settings.restore_retry = nil, nil
    end
end
function Settings.sync()
    local want = ui.dota_meepo:Get() and local_meepo()
    if Settings.restore_retry then
        if os.time() < Settings.restore_retry then return end
        Settings.restore_retry = nil
        Settings.restore()
        return
    end
    if not want then
        Settings.restore()
        return
    end
    if Settings.saved then return end
    local storage = Utils.storage()
    if not storage then return end
    local saved = Settings.load(storage)
    if not saved then return end
    for _, spec in ipairs(K.MEEPO_DOTA) do
        if saved[spec.name] == nil then saved[spec.name] = Settings.read(spec) end
    end
    storage.dota_restore = saved
    local verified = Settings.load(storage)
    if not verified then return end
    for _, spec in ipairs(K.MEEPO_DOTA) do
        if verified[spec.name] ~= saved[spec.name] then return end
    end
    Settings.saved = verified
    for _, spec in ipairs(K.MEEPO_DOTA) do
        if verified[spec.name] ~= nil and verified[spec.name] ~= spec.value then Settings.write(spec, spec.value) end
    end
end
do
    local managed = SafeguardRules.managed
    local function option(group, name)
        local root = db and db.dodger
        local branch = root and root[group]
        local entry = branch and branch[name]
        if entry and type(entry.value) == "number" then return entry end
    end
    local function active()
        local w = Menu.Find("General", "Main", "Safeguard", "Main", "General", "Enable")
            or Menu.Find("General", "Main", "Dodger", "Main", "General", "Enable")
        return w and w:Get() or false
    end
    local function known(v) return v == 0 or v == 1 or v == 2 end
    function Settings.dodge_sync(stop)
        local storage = Utils.storage()
        if not storage then return end
        local enabled = not stop and ui.dx_share:Get() and ui.dodger:Get() and ui.synergy:Get()
            and local_meepo() and active()
        local saved = storage.dodge_backup
        if not enabled and not saved then return end
        for _, spec in ipairs(managed) do
            local name = spec[2]
            local entry = option(spec[1], name)
            if entry then
                local previous = saved and saved[name]
                local desired = spec[3] or 0
                local apply = enabled and (spec[3] == nil or spec[4] == "items" or ui.dx_neutral:Get())
                    and DodgeStats.allowed(name)
                if apply and known(entry.value) and entry.value ~= desired then
                    if not saved then
                        storage.dodge_backup = {}
                        saved = storage.dodge_backup
                    end
                    local original = entry.value
                    if saved and previous == nil then saved[name] = original end
                    if saved and known(saved[name]) then entry.value = desired end
                elseif not apply and known(previous) then
                    if entry.value == desired then entry.value = previous end
                    if entry.value ~= desired then saved[name] = nil end
                end
            end
        end
        if saved and not next(saved:to_table()) then storage.dodge_backup = nil end
    end
    function Settings.dodge_status()
        local result = { native = active(), synergy = ui.synergy:Get(), share = ui.dx_share:Get(), rules = {} }
        result.routes = {}
        local store = Utils.storage()
        local backup = store and store.dodge_backup
        for _, spec in ipairs(managed) do
            local name = spec[2]
            if not spec[3] then
                local entry = option(spec[1], name)
                result.routes[name] = { native_value = entry and entry.value, previous = backup and backup[name],
                    rule = DodgeStats.allowed(name), present = entry ~= nil }
            end
        end
        for _, rule in ipairs(DodgeStats.rules) do
            local id = rule[1]
            result.rules[id] = ui.dx_rules:Get(id)
        end
        local d = S.dx
        if d and ui.dx:Get() then
            result.events = {}
            result.counts = { total = d.total, orders = d.orders, exits = d.exits, hits = d.hits }
            for i = math.max(1, d.total - 63), d.total do
                result.events[#result.events + 1] = d.events[(i - 1) % 64 + 1].log
            end
        end
        for _, name in ipairs({ "meepo_petrify", "earthshaker_fissure", "vengefulspirit_magic_missile",
            "bex_cosmic_horrors", "bex_howling_mass",
            "drow_ranger_wave_of_silence", "oracle_fortunes_end", "vengefulspirit_nether_swap" }) do
            local entry = option(name == "meepo_petrify" and "dodges_values" or "dangerous_values", name)
            if entry then result[name] = entry.value end
        end
        result.items = {}
        for _, name in ipairs({ "item_blink", "item_blood_grenade", "item_bloodslinger", "item_brick",
            "item_ethereal_blade", "item_gungir", "item_harpoon", "item_meteor_hammer", "item_nullifier",
            "item_orchid", "item_rod_of_atos", "item_urn_of_shadows" }) do
            local entry = option("dangerous_values", name)
            if entry then result.items[name] = entry.value end
        end
        local chance = Menu.Find("General", "Main", "Safeguard", "Main", "Conditions", "Chance of Dodge")
            or Menu.Find("General", "Main", "Dodger", "Main", "Conditions", "Chance of Dodge")
        local channel = Menu.Find("General", "Main", "Safeguard", "Main", "Conditions", "Dont Interrupt Channelling Abilities")
            or Menu.Find("General", "Main", "Dodger", "Main", "Conditions", "Dont Interrupt Channelling Abilities")
        if chance then result.chance = chance:Get() end
        if channel then result.protect_channel = channel:Get() end
        result.neutral = ui.dx_neutral:Get()
        for _, spec in ipairs(managed) do
            if spec[3] ~= nil then
                local entry = option(spec[1], spec[2])
                if entry then result[spec[2]] = entry.value end
            end
        end
        if Engine.IsInGame() then
            for _, h in ipairs(Heroes.GetAll() or EMPTY) do
                if Entity.IsEntity(h) and NPC.GetUnitName(h) == "npc_dota_hero_void_spirit" then
                    local a = NPC.GetAbility(h, "void_spirit_astral_step")
                    if a then result.astral_damage = Ability.GetLevelSpecialValueFor(a, "pop_damage", 0) end
                end
            end
        end
        return result
    end
end

function script.OnFrame()
    ui.updater.draw()
    local now = os.time()
    if Settings.dodge_at ~= now then
        Settings.dodge_at = now
        Settings.dodge_sync(false)
    end
    if Settings.saved or (ui.enable:Get() and ui.dota_meepo:Get()) then Settings.sync() end
end

function Trace.publish_snapshot(main,now)
    if S.trace_next and now<S.trace_next and S.trace_anchor==S.anchor then return end
    S.trace_next,S.trace_anchor=now+0.08,S.anchor
    local anchor=ui.anchor:Get() and S.anchor
    OpenAIFiveMeepoTelemetry={
        at=now,hero=Entity.GetIndex(main),match=tostring(GameRules.GetMatchID()),
        anchor=anchor and Entity.IsEntity(anchor) and tostring(Entity.GetIndex(anchor)) or "none",
        settings=string.format("script=%s anchor_on=%s save_poof=%s save_dig=%s save_shard=%s save_tp=%s own_dodge=%s poof_hp=%s dig_hp=%s shard_hp=%s poof_for=%s bkb_on=%s",
            tostring(ui.enable:Get()),tostring(ui.anchor:Get()),tostring(ui.save_poof:Get()),tostring(ui.save_dig:Get()),
            tostring(ui.save_shard:Get()),tostring(ui.save_tp:Get()),tostring(ui.dodger:Get()),
            tostring(ui.save_poof_hp:Get()),tostring(ui.save_dig_hp:Get()),tostring(ui.save_shard_hp:Get()),
            ({[0]="all","clones","main"})[ui.save_who:Get()] or "?",tostring(ui.save_bkb:Get()))
    }
end

function Settings.clear_match()
    OpenAIFiveMeepoTelemetry=nil
    Trace.retry_at = nil
    Settings.restore()
    Panel.restore_portraits()
    S = new_match()
    performance.reset()
end

function script.OnGameEnd()
    Settings.dodge_sync(true)
    Settings.clear_match()
    Settings.started, Settings.net_stats = nil, {}
end
function Unit.taunt_mod(u)
    if not alive(u) then return end
    for _, name in ipairs(K.MOD_TAUNT) do
        if NPC.HasModifier(u, name) then return name end
    end
    for _, modifier in ipairs(NPC.GetModifiers(u) or EMPTY) do
        local name = Modifier.GetName(modifier)
        if type(name) == "string" and name:find("_fear", 1, true) then return name end
    end
end

function Orders.anti_init()
    if not ui.anti_init:Get() or not S.main then return end
    S.enemy_jump = S.enemy_jump or {}
    for _, entry in ipairs(S.enemies) do
        local enemy = entry.u
        if targetable(enemy) then
            local id = index(enemy)
            local prev = S.enemy_jump[id]
            local here = entry.pos
            local jumped = prev and prev.u == enemy and entry.at - prev.at <= 0.28 and distance(here, prev.pos) >= 450
            local charging = NPC.HasModifier(enemy, "modifier_spirit_breaker_charge_of_darkness")
            S.enemy_jump[id] = entry
            if jumped or charging then
                local close = false
                for _, u in ipairs(S.units) do
                    if not absent(u) and distance(pos(u), here) <= (charging and 1100 or 750) then
                        close = true
                        break
                    end
                end
                if close and net_at(S.units, enemy, here, "mcl_anti_net", false) then return end
            end
        end
    end
end
function Panel.draw_target_ring()
    if not ui.target_ring:Get() or not ui.combo_key:IsDown() or not S.target or not targetable(S.target) then return end
    local point, visible = Render.WorldToScreen(pos(S.target))
    if not visible or not point then return end
    Render.Circle(point, 42, Color(255, 92, 92, 210), 2, 0, 1, false, 28)
    if S.main and alive(S.main) then
        local from, from_visible = Render.WorldToScreen(pos(S.main))
        if from_visible and from then Render.Line(from, point, Color(255, 92, 92, 120), 1) end
    end
end

do
    local function refresh_libraries(main)
        if not ui.wg:Get() then return end
        if not S.wg then
            Windguild.scan()
            S.wg_recheck = S.now + 2
        elseif S.wg_recheck and S.now >= S.wg_recheck then
            S.wg_recheck = nil
            Windguild.scan()
        end
        if ui.rescue_trace:Get() and S.now >= (S.wg_observe_at or -math.huge) then Windguild.observe(main) end
    end

    local function update_defense(main, held, clock)
        local main_record = record(main)
        local urgent = S.blink or S.shard_danger or next(S.dodge_zones) or (main_record and main_record.forecast)
        S.next_tick = S.now + (urgent and 0.04 or 0.055)

        local started = clock and clock()
        if (ui.safe_combo:Get() and (held or S.blink))
            or (ui.dodger:Get() and ui.dodger_blink:Get())
            or (next(S.carries) and ui.save_tools:Get("fling"))
            or ui.save_poof:Get() then
            Combat.refresh_wards()
        end
        local zones = Dodge.run()
        if started then performance.record(performance.dodger, started, clock()) end
        started = clock and clock()
        Forecast.update()
        if started then performance.record(performance.forecast, started, clock()) end
        Rescue.guard_with_bkb()
        if S.blink and Combat.rescue_overrides_blink(S.blink) then Combat.cancel_blink() end
        Orders.run_cast_guard()
        Combat.protect_poofs()
        Rescue.guard_shard()
        handle_carries(held)
        started = clock and clock()
        Rescue.team()
        Rescue.finish_shard_guard()
        if started then performance.record(performance.save, started, clock()) end
        return zones
    end

    local function suspend_farm()
        if
            ui.farm_enable:Get()
            and ui.farm_markers:Get()
            and ui.risk_map:Get()
            and S.now >= (S.risk_refresh or -math.huge)
        then
            Farm.update_risks()
            S.risk_refresh = S.now + 0.35
        end
        if S.farm_suspended then return end
        S.farm_suspended = true
        S.farm_assign = {}
        for _, r in pairs(S.records) do
            r.stack, r.farm_rate, r.farm_status, r.wave_pos = nil, nil, nil, nil
        end
    end

    local function update_farm(clock)
        if S.farm_suspended and ui.smart_farm:Get() and ui.farm_enable:Get() then S.next_farm = S.now end
        S.farm_suspended = nil
        local started = clock and clock()
        Farm.run()
        if started then performance.record(performance.farm, started, clock()) end
    end

    local function update_actions(main, blocked, clock)
        local held = not blocked and ui.combo_key:IsDown()
        local due = not S.next_tick or S.now >= S.next_tick
        local zones
        if due then
            Rescue.select_anchor()
            zones = update_defense(main, held, clock)
        end
        if not blocked then Combat.hotkeys() end
        if not due then
            if S.cb then Block.tick(blocked or held) end
            return
        end

        Farm.protect_workers(held)
        Rescue.maintain_fountain_anchor(zones)
        Combat.interrupt_tp()
        Orders.anti_init()
        if not held or ui.farm_markers:Get() or next(S.stack_watch) then Farm.scan() end
        local fighting = Combat.run(held)
        Block.tick(blocked or fighting)
        if fighting then
            suspend_farm()
        else
            update_farm(clock)
        end
        Rescue.hold_receivers()
    end

    function script.OnUpdate()
        Controls.refresh_bind_names()
        local main, player = local_meepo()
        if not main then
            if not Engine.IsInGame() then
                if Settings.started then script.OnGameEnd() end
            elseif S.main then
                Settings.clear_match()
            end
            return
        end
        if GameRules.IsPaused() then return end
        local now = GameRules.GetGameTime()
        if S.main and (S.main ~= main or S.player ~= player or now < S.now) then script.OnGameEnd() end
        Settings.started = true
        local clock = performance.clock
        local started = clock and clock()
        S.now, S.main, S.player = now, main, player
        if not Trace.registered then Trace.sync_registration() end
        local world_start = clock and clock()
        world(main, player)
        if world_start then performance.record(performance.world, world_start, clock()) end
        refresh_libraries(main)
        local blocked = input_blocked()
        if not blocked and ui.pick_low:IsPressed() and #S.units > 0 then
            local unit = Unit.weakest()
            if unit then select_units({ unit }, false) end
        end
        if ui.rescue_trace:Get() then Trace.update_rescue_trace(main) end
        map_objects()
        update_actions(main, blocked, clock)
        if Entity.IsAlive(main) then Trace.publish_snapshot(main, now) end
        if started then performance.record(performance.update, started, clock()) end
    end
end

function Trace.read_order_trace()
    local enabled = ui.order_trace:Get()
    local guarded = {}
    if enabled and ui.farm_rescue:Get() and ui.farm_enable:Get() then
        for _, u in ipairs(S.units) do
            local r = record(u)
            if r and r.auto_farm then guarded[#guarded + 1] = r.slot end
        end
    end
    return {
        enabled = enabled,
        in_game = Engine.IsInGame(),
        units = #S.units,
        guarded_slots = guarded,
        orders = enabled and S.order_trace or {},
        wave_block = S.cb and (next(S.cb.tasks) and "blocking" or "waiting") or "idle",
        smart_combo = ui.safe_combo:Get(),
        limit_chase = ui.safe_chase:Get(),
        cover_slot = S.combo_cover and record(S.combo_cover) and record(S.combo_cover).slot or 0,
        net_delay = S.net_bias or 0,
        reload_key = Settings.reload_bind and Settings.reload_bind:Get() or -1,
        manual_seconds = ui.manual_seconds:Get(),
        net_stats = Settings.net_stats,
        saves_enabled = ui.enable:Get(),
        save_poof = ui.save_poof:Get(), save_dig = ui.save_dig:Get(),
        save_shard = ui.save_shard:Get(), save_tp = ui.save_tp:Get(),
        anchor_enabled = ui.anchor:Get(),
        anchor_slot = record(S.anchor) and record(S.anchor).slot or 0,
        anchor_home = alive(S.anchor) and S.fountain and distance(pos(S.anchor), S.fountain) <= 410 or false,
        dodge_enabled = ui.dodger:Get(),
        dodge_profile = Settings.dodge_status(),
        dodge_blink = ui.dodger_blink:Get(),
        dodge_diagnostics = ui.dx:Get(),
        farm_rescue = ui.farm_rescue:Get(),
        avoid_seconds = ui.farm_avoid:Get(),
        ambush_count = #S.ambushes,
        reserve_poof = ui.farm_guard:Get(),
        farm_travel = ui.farm_travel:Get(),
        net_events = enabled and S.net_events or {},
        farm_enabled = ui.farm_enable:Get(),
        farm_mode = ui.farm_who:Get(),
        combo_mode = ui.combo_who:Get(),
    }
end

function Trace.register(bridge)
    if Trace.registered then return Trace.status end
    if type(bridge) ~= "table" or type(bridge.tool) ~= "function" then return "qMCP unavailable. Console only." end
    local registered, reason = bridge.tool(
        "get_meepo_order_trace",
        "Reads the last 64 observed orders for the local Meepo and clones. Order log must be enabled in OpenAI Five.",
        {},
        Trace.read_order_trace
    )
    if registered == false then return "qMCP registration failed: " .. tostring(reason or "unavailable") end
    Trace.registered = true
    Trace.retry_at = nil
    return "Registered get_meepo_order_trace with qMCP."
end

function Trace.sync_registration()
    if Trace.registered then return true end
    if Trace.retry_at and S.now < Trace.retry_at then return false end
    if type(ai_bridge) ~= "table" or type(ai_bridge.tool) ~= "function" then
        Trace.status = "qMCP unavailable. Console only."
        Trace.retry_at = S.now + 1
        return false
    end
    Trace.status = Trace.register(ai_bridge)
    if Trace.registered then
        if ui.order_trace:Get() then Trace.report_status() end
        return true
    end
    Trace.retry_at = S.now + 1
    return false
end

function script.OnScriptsLoaded()
    local storage = Utils.storage()
    local reload = Menu.Find("SettingsHidden", "", "", "", "Main", "Reload Bind")
    if reload and reload:Type() == Enum.WidgetType.MenuBind then Settings.reload_bind = reload end
    if storage and storage.dota_restore ~= nil then Settings.saved = Settings.load(storage) end
    if storage and not storage.dx_five_initialized then
        ui.dx:Set(true)
        if ui.dx:Get() then storage.dx_five_initialized = true end
    end
    ui.updater.refresh_ui()
    if not Trace.sync_registration() and ui.order_trace:Get() then Trace.report_status() end
end

function script.OnUpdateEx()
    ui.updater.tick()
end

return script
