require("mason").setup()
require("mason-lspconfig").setup {
	ensure_installed = require("config.toolchains").available_servers(),
	automatic_enable = false,
}
