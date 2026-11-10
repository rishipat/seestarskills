SKILL ?= seestar-backup
SKILLS_DIR ?= $(HOME)/.agents/skills

.PHONY: install
install:
	@set -eu; \
	src="skills/$(SKILL)"; dest="$(SKILLS_DIR)/$(SKILL)"; \
	test -f "$$src/SKILL.md" || { echo "Unknown skill: $(SKILL)" >&2; exit 1; }; \
	mkdir -p "$(SKILLS_DIR)"; \
	mkdir "$$dest" || { echo "Cannot install to $$dest. Check for an existing installation." >&2; exit 1; }; \
	if ! cp -Rp "$$src/." "$$dest/"; then rm -rf "$$dest"; exit 1; fi; \
	printf 'Installed %s\n' "$$dest"
