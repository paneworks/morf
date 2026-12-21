-- The weather, from wttr.in: one request every half hour for
-- `weatherLocation`, read for the conditions now, sunrise and sunset, and
-- three days of highs and lows. `weatherUnits` picks Celsius or Fahrenheit.

local morf = require("morf")
local config = require("config")
local services = require("services")

local weather = {}

weather.state = morf.state {
  ready = false,
  error = "",
  location = config.weatherLocation,
  temperature = "",
  feels = "",
  humidity = "",
  wind = "",
  description = "",
  icon = "cloud",
  sunrise = "",
  sunset = "",
  updated = "",
  days = {},            -- { id, name, icon, high, low }
}
local state = weather.state

local metric = config.weatherUnits ~= "imperial"
local unit = metric and "°C" or "°F"

-- wttr.in's WWO codes, each group under one symbol.
local GROUPS = {
  partly_cloudy_day = { 116 }, cloud = { 119, 122 }, foggy = { 143, 248, 260 },
  rainy = { 176, 263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359 },
  weather_mix = { 182, 185, 281, 284, 311, 314, 317, 350, 362, 365, 374, 377 },
  weather_snowy = { 179, 227, 230, 320, 323, 326, 329, 332, 335, 338, 368, 371 },
  thunderstorm = { 200, 386, 389, 392, 395 },
}
local CODES = { [113] = "sunny" }
for symbol, codes in pairs(GROUPS) do
  for _, code in ipairs(codes) do CODES[code] = symbol end
end

local function icon_for(code, is_day)
  local number = tonumber(code)
  if number == 113 and is_day == false then return "clear_night" end
  return CODES[number] or "cloud"
end

--- `05:32 AM` from wttr.in as the clock format wants it.
local function clock(text)
  if config.clockFormat == "12h" then return text end
  local hour, minute, half = tostring(text):match("(%d+):(%d+)%s*(%a%a)")
  if not hour then return tostring(text) end
  hour = tonumber(hour)
  if half:upper() == "PM" and hour < 12 then hour = hour + 12 end
  if half:upper() == "AM" and hour == 12 then hour = 0 end
  return string.format("%02d:%s", hour, minute)
end

local function weekday(date)
  local at = morf.time.parse(tostring(date or ""))
  return at and morf.time.format("%a", at) or nil
end

local function parse(text)
  local ok, data = pcall(morf.json.decode, text)
  if not ok or type(data) ~= "table" then return false end
  local current = (data.current_condition or {})[1]
  if type(current) ~= "table" then return false end
  state.temperature = tostring(metric and current.temp_C or current.temp_F) .. unit
  state.feels = tostring(metric and current.FeelsLikeC or current.FeelsLikeF) .. "°"
  state.humidity = tostring(current.humidity) .. "%"
  state.wind = metric and (current.windspeedKmph .. " km/h") or (current.windspeedMiles .. " mph")
  state.description = ((current.weatherDesc or {})[1] or {}).value or ""
  local hour = morf.time.date().hour
  state.icon = icon_for(current.weatherCode, hour >= 6 and hour < 19)
  local days = {}
  for index, day in ipairs(data.weather or {}) do
    if index > 3 then break end
    local astronomy = (day.astronomy or {})[1] or {}
    if index == 1 then
      state.sunrise = clock(astronomy.sunrise or "")
      state.sunset = clock(astronomy.sunset or "")
    end
    local midday = (day.hourly or {})[5] or (day.hourly or {})[1] or {}
    days[#days + 1] = {
      id = day.date or tostring(index),
      name = weekday(day.date) or ("Day " .. index),
      icon = icon_for(midday.weatherCode, true),
      high = tostring(metric and day.maxtempC or day.maxtempF) .. "°",
      low = tostring(metric and day.mintempC or day.mintempF) .. "°",
    }
  end
  state.days:replace(days, "id")
  local area = ((data.nearest_area or {})[1] or {})
  local city = ((area.areaName or {})[1] or {}).value
  if type(city) == "string" and city ~= "" and config.weatherLocation == "" then state.location = city end
  state.ready, state.error = true, ""
  return true
end

local fetching = false

function weather.refresh()
  if fetching then return end
  fetching = true
  local location = config.weatherLocation:gsub(" ", "+")
  services.run({ "curl", "-sL", "--max-time", "15", "https://wttr.in/" .. location .. "?format=j1" },
    function(result)
      fetching = false
      if not result.ok or not parse(result.stdout) then
        state.error = "No weather right now"
        return
      end
      state.updated = morf.time.format("%H:%M")
    end)
end

weather.refresh()
morf.time.timer(30 * 60 * 1000, weather.refresh, true)

return weather
