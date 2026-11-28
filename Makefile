BIN_DIR        := $(HOME)/.local/bin
SYSTEMD_DIR    := $(HOME)/.config/systemd/user
AGY_CONFIG_DIR ?= $(HOME)/.gemini/antigravity-cli
AGY_STATUSLINE := $(CURDIR)/scripts/antigravity-statusline/statusline.py

BINS   := $(shell find '$(DIR)' -maxdepth 1 -type f -perm -u+x 2>/dev/null)
UNITS  := $(wildcard $(DIR)/*.service $(DIR)/*.timer)
TIMERS := $(notdir $(filter %.timer,$(UNITS)))

.PHONY: install uninstall check

check:
	@test -d '$(DIR)' || { echo 'usage: make install|uninstall DIR=scripts/<name>' >&2; exit 1; }

install: check
	$(if $(BINS),install -Dm755 -t '$(BIN_DIR)' $(BINS))
	$(if $(UNITS),install -Dm644 -t '$(SYSTEMD_DIR)' $(UNITS))
	$(if $(UNITS),systemctl --user daemon-reload)
	$(if $(TIMERS),systemctl --user enable --now $(TIMERS))

uninstall: check
	$(if $(TIMERS),systemctl --user disable --now $(TIMERS) || true)
	rm -fv $(addprefix $(BIN_DIR)/,$(notdir $(BINS))) $(addprefix $(SYSTEMD_DIR)/,$(notdir $(UNITS)))
	$(if $(UNITS),systemctl --user daemon-reload)
