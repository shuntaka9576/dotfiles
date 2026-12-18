all: fmt switch mcp paco

init: switch

update:
	nix flake update
	nix run github:berberman/nvfetcher -- -c "$(HOME)/dotfiles/nvfetcher.toml" -o "_sources"
	$(MAKE)

switch:
	@rm -f "$(HOME)/Library/Application Support/Claude/claude_desktop_config.json.backup"
	sudo nix run github:LnL7/nix-darwin --extra-experimental-features 'flakes nix-command' -- switch --flake "path:.#shuntaka"

mcp: clean-mcp
	jsonnet --ext-str HOME="$$HOME" home-manager/programs/agent/mcp/mcp-general.jsonnet > home-manager/programs/agent/mcp/.mcp-general.json
	jsonnet --ext-str HOME="$$HOME" home-manager/programs/agent/mcp/mcp-code.jsonnet > home-manager/programs/agent/mcp/.mcp-code.json
	bun run home-manager/programs/agent/mcp/sync-mcp.ts

clean-mcp:
	rm -f home-manager/programs/agent/mcp/.mcp-general.json
	rm -f home-manager/programs/agent/mcp/.mcp-code.json
	rm -f home-manager/programs/opencode/.opencode.jsonc

paco:
	bun run home-manager/programs/paco/sync-paco.ts

rex-capture:
	python3 home-manager/programs/rex/settings-sync.py capture

rex-apply:
	python3 home-manager/programs/rex/settings-sync.py apply

rex-diff:
	python3 home-manager/programs/rex/settings-sync.py diff

rex-test:
	python3 -B -m unittest -v home-manager/programs/rex/test_settings_sync.py

gc:
	sudo -H nh clean all --keep 3

gc-dry:
	sudo -H nh clean all --keep 3 --dry

fmt:
	nix fmt

STAMPS_DIR := .stamps
MISE_TOML := home-manager/programs/mise/mise.toml
DEFAULT_PYTHON_PKGS := home-manager/programs/mise/.default-python-packages
DEFAULT_GO_PKGS := home-manager/programs/mise/.default-go-packages
CLAUDE_VERSION := home-manager/programs/claude/.claude-version
PI_SETTINGS := home-manager/programs/pi/settings.json

tools: $(STAMPS_DIR)/tools-install $(STAMPS_DIR)/tools-default-packages $(STAMPS_DIR)/tools-claude $(STAMPS_DIR)/tools-pi

$(STAMPS_DIR)/tools-install: $(MISE_TOML)
	mise install
	@mkdir -p $(STAMPS_DIR)
	@touch $@

$(STAMPS_DIR)/tools-default-packages: $(DEFAULT_PYTHON_PKGS) $(DEFAULT_GO_PKGS) $(STAMPS_DIR)/tools-install
	mise install python --force
	mise install go --force
	@mkdir -p $(STAMPS_DIR)
	@touch $(STAMPS_DIR)/tools-install $@

$(STAMPS_DIR)/tools-claude: $(CLAUDE_VERSION)
	@bash home-manager/programs/claude/install.sh
	@mkdir -p $(STAMPS_DIR)
	@touch $@

$(STAMPS_DIR)/tools-pi: $(PI_SETTINGS) $(STAMPS_DIR)/tools-install
	mise exec -- pi update --extensions
	@mkdir -p $(STAMPS_DIR)
	@touch $@

tools-install:
	mise install
	@mkdir -p $(STAMPS_DIR)
	@touch $(STAMPS_DIR)/tools-install

tools-upgrade:
	mise upgrade

tools-prune:
	mise prune -y

tools-default-packages:
	mise install python --force
	mise install go --force
	@mkdir -p $(STAMPS_DIR)
	@touch $(STAMPS_DIR)/tools-install $(STAMPS_DIR)/tools-default-packages

tools-claude:
	@bash home-manager/programs/claude/install.sh
	@mkdir -p $(STAMPS_DIR)
	@touch $(STAMPS_DIR)/tools-claude

tools-pi:
	mise exec -- pi update --extensions
	@mkdir -p $(STAMPS_DIR)
	@touch $(STAMPS_DIR)/tools-pi

clean-stamps:
	rm -rf $(STAMPS_DIR)

clean: clean-mcp clean-stamps tools-prune gc

.PHONY: all init update switch mcp clean-mcp paco rex-capture rex-apply rex-diff rex-test gc gc-dry fmt tools tools-install tools-upgrade tools-prune tools-default-packages tools-claude tools-pi clean-stamps clean
