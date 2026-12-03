local parsers = {
	"c",
	"lua",
	"vim",
	"vimdoc",
	"query",
	"elixir",
	"heex",
	"javascript",
	"typescript",
	"tsx",
	"html",
	"markdown",
	"markdown_inline",
	"rust",
	"go",
	"gomod",
	"gosum",
	"gotmpl",
	"json",
	"terraform",
	"yaml",
	"java",
	"kotlin",
	"zig",
	"graphql",
	"haskell",
}

local function install_parsers()
	require('nvim-treesitter').install(parsers)
end

-- nvim-treesitter needs tree-sitter-cli >= 0.26.1. Let Mason provide it and
-- wait for the install to finish before installing parsers on a fresh machine.
local ok, registry = pcall(require, 'mason-registry')
if ok then
	-- Make sure the registry is available before looking the package up.
	registry.refresh(function()
		local found, pkg = pcall(registry.get_package, 'tree-sitter-cli')
		if not found or pkg:is_installed() then
			return install_parsers()
		end
		pkg:install({}, function(success, err)
			if success then
				install_parsers()
			else
				vim.notify('Failed to install tree-sitter-cli: ' .. tostring(err), vim.log.levels.ERROR)
			end
		end)
	end)
else
	install_parsers()
end

-- Enable highlighting for all filetypes
vim.api.nvim_create_autocmd('FileType', {
	pattern = '*',
	callback = function()
		pcall(vim.treesitter.start)
	end,
})

