# siu-toba-modern — instrucciones de agente

- Guía compartida: `../../AGENTS.md`. Mandato B3: `../siu-modernization/docs/engineering/SIU_B3_MANDATO.md`.
- Rol: fork PHP modificado; su `.git` es el common dir de los 8 worktrees vinculados, que viven en `../.worktrees/{cli,integration,nucleo,persistencia,rest,seguridad,ui,v3.4.3}`.
- Leer primero: `README.md`, `../siu-modernization/CLAUDE.md`, `../siu-modernization/docs/CONTRACTS.md` y `../siu-modernization/.claude/rules/toba-compat.md`.
- Ownership: un dueño por contrato o archivo; los worktrees se reparan con `git worktree repair`, nunca con clone+delete. No mover rutas ni remotos.
- Comandos: `make status`, `make quick` y gates por lote se ejecutan en `../siu-modernization`; aquí sólo inspección focal (`git status`, `git worktree list`).
- Prohibido: push, migraciones o cambios en `../../legacy/`, suites/Docker por edición y secretos reales.
