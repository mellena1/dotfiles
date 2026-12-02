SERVICES := $(notdir $(wildcard systemd/.config/systemd/user/*.service))
STOW_PACKAGES := $(patsubst %/,%,$(wildcard */))

all: stow opencode-cli enable-services

# No directory folding: link files individually so apps that write into config
# dirs (e.g. systemctl's *.target.wants/) can't write through into this repo.
stow:
	stow --verbose --target=$$HOME --restow --no-folding $(STOW_PACKAGES)

# cli.json can't be stowed (opencode rewrites it in place), so build it instead.
opencode-cli:
	@sh opencode/merge-cli-config.sh

delete:
	stow --verbose --target=$$HOME --delete --no-folding $(STOW_PACKAGES)

enable-services:
	@if ! command -v systemctl >/dev/null 2>&1 || [ ! -d /run/systemd/system ]; then \
		echo "systemd not running, skipping service enable"; \
		exit 0; \
	fi; \
	for svc in $(SERVICES); do \
		cmd=$$(sed -n 's/^ExecStart=//p' "systemd/.config/systemd/user/$$svc" | head -n1 | sed 's/^-//' | cut -d' ' -f1 | sed "s|%h|$$HOME|g"); \
		if [ -n "$$cmd" ] && [ ! -x "$$cmd" ]; then \
			echo "skipping $$svc ($$cmd not installed)"; \
		else \
			systemctl --user enable --now "$$svc"; \
		fi; \
	done

# systemctl disable also removes the stow-created unit symlinks, so re-stow
# them afterward. Only the generated *.wants links should go away.
disable-services:
	@if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then \
		for svc in $(SERVICES); do \
			systemctl --user disable --now "$$svc" || true; \
		done; \
		stow --target=$$HOME --restow --no-folding systemd; \
		systemctl --user daemon-reload; \
	else \
		echo "systemd not running, skipping service disable"; \
	fi
