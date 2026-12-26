local ghcup_bin = vim.fn.expand('~/.ghcup/bin')
if vim.fn.executable('ghcup') ~= 1 and vim.fn.executable(ghcup_bin .. '/ghcup') == 1 then
	vim.env.PATH = ghcup_bin .. ':' .. vim.env.PATH
end

-- External toolchains required to install or run each language server.
local servers = {
	{ 'gopls', { 'go' } },
	{ 'lua_ls' },
	{ 'rust_analyzer', { 'cargo', 'rustc' } },
	{ 'terraformls' },
	{ 'ts_ls', { 'node', 'npm' } },
	{ 'eslint', { 'node', 'npm' } },
	{ 'pylsp', { 'python3' } },
	{ 'kotlin_lsp' },
	{ 'zls', { 'zig' } },
	{ 'graphql', { 'node', 'npm' } },
	{ 'gradle_ls', { 'java' } },
	{ 'jdtls', { 'java' } },
	{ 'hls', { 'ghcup' } },
}

local M = {}

function M.available_servers()
	local available = {}
	for _, entry in ipairs(servers) do
		local name, required = entry[1], entry[2] or {}
		local ok = true
		for _, executable in ipairs(required) do
			if vim.fn.executable(executable) ~= 1 then
				ok = false
				break
			end
		end
		if ok then
			table.insert(available, name)
		end
	end
	return available
end

return M
