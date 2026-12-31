-- Server (login) and preset-binding rules for the Audiobookshelf applet.
--
-- A "server" is one Audiobookshelf address with its API key and library. It has
-- a stable id generated once when it is added and never reused; saved preset
-- bindings and resume caches carry that id in their _account field.
local string = require("string")
local table = require("table")
local tostring, pairs, ipairs, type, tonumber = tostring, pairs, ipairs, type, tonumber

local M = {}

local DEFAULT_PORT = 13378

local function urlEncode(value)
	return (string.gsub(tostring(value or ""), "([^%w%-_%.~])", function(char)
		return string.format("%%%02X", string.byte(char))
	end))
end

function M.list(settings)
	if settings and type(settings.servers) == "table" then return settings.servers end
	return {}
end

function M.server(settings, id)
	if id == nil or id == "" then return nil end
	for _, server in ipairs(M.list(settings)) do
		if server.id == id then return server end
	end
	return nil
end

function M.configuredServer(settings, id)
	local server = M.server(settings, id)
	if not server then return nil end
	local host = tostring(server.host or "")
	local apiKey = tostring(server.apiKey or "")
	if host == "" or apiKey == "" then return nil end
	return server
end

function M.configured(settings, id)
	return M.configuredServer(settings, id) ~= nil
end

function M.configuredServers(settings)
	local list = {}
	for _, server in ipairs(M.list(settings)) do
		if M.configuredServer(settings, server.id) then list[#list + 1] = server end
	end
	return list
end

function M.label(server)
	if not server then return "" end
	local name = tostring(server.name or "")
	if name ~= "" then return name end
	local host = tostring(server.host or "")
	if host ~= "" then return host end
	return tostring(server.apiKey or "")
end

function M.defaultId(settings)
	local servers = M.configuredServers(settings)
	if #servers == 1 then return servers[1].id end
	return nil
end

function M.port(server)
	return tonumber(server and server.port) or DEFAULT_PORT
end

function M.baseUrl(settings, id)
	local server = M.server(settings, id)
	if not server or tostring(server.host or "") == "" then return "" end
	local port = M.port(server)
	return "http://" .. tostring(server.host) .. (port ~= 80 and (":" .. tostring(port)) or "")
end

function M.apiKey(settings, id)
	local server = M.server(settings, id)
	return server and tostring(server.apiKey or "") or ""
end

-- StreamPlayer builds its own request and can send no headers: the API key
-- rides in the query, the way the Subsonic applet's token does.
function M.fileUrl(settings, id, itemId, ino)
	return M.baseUrl(settings, id) .. "/api/items/" .. tostring(itemId) .. "/file/" .. tostring(ino) ..
		"?token=" .. urlEncode(M.apiKey(settings, id))
end

function M.coverUrl(settings, id, itemId, width)
	return M.baseUrl(settings, id) .. "/api/items/" .. tostring(itemId) .. "/cover?width=" ..
		tostring(width or 300)
end

function M.addServer(settings)
	settings.servers = settings.servers or {}
	settings.nextServerId = tonumber(settings.nextServerId) or 1
	local id
	repeat
		id = "s" .. tostring(settings.nextServerId)
		settings.nextServerId = settings.nextServerId + 1
	until M.server(settings, id) == nil
	local server = {
		id = id,
		name = "",
		host = "",
		port = DEFAULT_PORT,
		apiKey = "",
		libraryId = "",
		progress = true,
	}
	settings.servers[#settings.servers + 1] = server
	return server
end

-- True when a server entry has not been filled in at all (still the defaults
-- addServer() writes). Used to drop an abandoned "Add new".
function M.isEmptyServer(server)
	if type(server) ~= "table" then return false end
	local function blank(value)
		return value == nil or tostring(value) == ""
	end
	if not blank(server.name) or not blank(server.host) or not blank(server.apiKey) or
		not blank(server.libraryId) then
		return false
	end
	if not blank(server.port) and tonumber(server.port) ~= DEFAULT_PORT then return false end
	if server.progress == false then return false end
	return true
end

-- Delete a server and the preset bindings / resume cache that belong only to
-- it. The applet stops playback first when that server owns the current book.
function M.removeServer(settings, id)
	local kept, found = {}, false
	for _, server in ipairs(M.list(settings)) do
		if server.id == id then
			found = true
		else
			kept[#kept + 1] = server
		end
	end
	if not found then return false end
	settings.servers = kept
	if type(settings.bindings) == "table" then
		for slot, binding in pairs(settings.bindings) do
			if type(binding) == "table" and binding._account == id then
				settings.bindings[slot] = nil
			end
		end
	end
	if type(settings.resumeCaches) == "table" then
		settings.resumeCaches[id] = nil
	end
	return true
end

-- One-time migration from the single-server settings layout to the server
-- list: the old host/port/apiKey/libraryId/progress become server s1 (named
-- after the host), bindings and the resume cache are tagged with it, and the
-- legacy keys are removed. Returns the settings table (jive contract) and a
-- changed flag.
local function normalizeServer(server)
	local changed = false
	local function set(key, value)
		if server[key] ~= value then
			server[key] = value
			changed = true
		end
	end
	set("name", tostring(server.name or ""))
	set("host", tostring(server.host or ""))
	local port = tonumber(server.port)
	if port == nil then set("port", DEFAULT_PORT) else set("port", port) end
	set("apiKey", tostring(server.apiKey or ""))
	set("libraryId", tostring(server.libraryId or ""))
	if server.progress == nil then set("progress", true) end
	return changed
end

function M.upgradeSettings(settings)
	if type(settings) ~= "table" then return settings, false end
	local changed = false
	if type(settings.servers) ~= "table" then
		local servers = {}
		local host = tostring(settings.host or "")
		local apiKey = tostring(settings.apiKey or "")
		if host ~= "" or apiKey ~= "" then
			servers[1] = {
				id = "s1",
				name = host,
				host = host,
				port = tonumber(settings.port) or DEFAULT_PORT,
				apiKey = apiKey,
				libraryId = tostring(settings.libraryId or ""),
				progress = settings.progress ~= false,
			}
		end
		settings.servers = servers
		settings.nextServerId = #servers + 1
		if servers[1] then
			if type(settings.bindings) == "table" then
				for _, binding in pairs(settings.bindings) do
					if type(binding) == "table" and binding._account == nil then
						binding._account = "s1"
					end
				end
			end
			if type(settings.resumeCache) == "table" then
				settings.resumeCaches = settings.resumeCaches or {}
				local cache = settings.resumeCache
				cache._account = "s1"
				settings.resumeCaches["s1"] = cache
			end
		end
		settings.resumeCache = nil
		settings.host, settings.port, settings.apiKey = nil, nil, nil
		settings.libraryId, settings.progress = nil, nil
		changed = true
	end

	-- Drop bindings of a server that does not exist (legacy data with no
	-- configured server).
	if type(settings.bindings) == "table" then
		for slot, binding in pairs(settings.bindings) do
			if type(binding) == "table" then
				if binding._account == nil or M.server(settings, binding._account) == nil then
					settings.bindings[slot] = nil
					changed = true
				end
			end
		end
	end
	if type(settings.resumeCaches) == "table" then
		for id in pairs(settings.resumeCaches) do
			if M.server(settings, id) == nil then
				settings.resumeCaches[id] = nil
				changed = true
			end
		end
	end

	local maxId = 0
	for index, server in ipairs(settings.servers) do
		if type(server) == "table" then
			if type(server.id) ~= "string" or server.id == "" then
				server.id = "s" .. tostring(index)
				changed = true
			end
			local number = tonumber(string.match(tostring(server.id), "^s(%d+)$"))
			if number and number > maxId then maxId = number end
			if normalizeServer(server) then changed = true end
		end
	end
	if (tonumber(settings.nextServerId) or 1) <= maxId then
		settings.nextServerId = maxId + 1
		changed = true
	end
	if settings.bindings == nil then
		settings.bindings = {}
		changed = true
	end
	if settings.resumeCaches == nil then
		settings.resumeCaches = {}
		changed = true
	end
	return settings, changed
end

return M