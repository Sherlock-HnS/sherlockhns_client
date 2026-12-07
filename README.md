# Sherlock HnS Client

Este addon fornece a interface, o spawnmenu administrativo, as visualizações das ferramentas, a playlist do LMS, os sons e o logo do Sherlock HnS.

## Instalação

Monte o item da Workshop na coleção do servidor ou instale o conteúdo de `addon/` em `garrysmod/addons/sherlockhns_client/`. Use o gamemode `sherlockhns_gamemode`, o Sherlock Custom Chat com o marcador de integração v1, a base Sherlock Parakeets e o addon **Outfitter HnS** ([`Sherlock-HnS/outfitter`](https://github.com/Sherlock-HnS/outfitter), que substitui o antigo `sherlock-outfitter`). O botão **Outfits** no menu do cliente abre a interface de seleção de outfits do Outfitter. O gamemode carrega o cliente depois dos plugins. Instalar o addon em Sandbox não registra hooks, armas, painéis ou comandos.

Em `server.cfg`, defina `sherlockhns_client_workshop_id "ID_DO_ITEM"`. Ao entrar, os jogadores recebem os assets pela Workshop e o Lua pelo canal nativo do GMod.

## Publicação

Disponibilize os secrets `STEAM_USER`, `STEAM_PASS` e `STEAM_SHARED_SECRET` ao repositório. Em Actions, rode **Sherlock HnS Client Workshop** com **create_new** para criar o item do cliente. Salve o ID retornado na variável de repositório `WORKSHOP_ID` e use o mesmo valor no servidor. Atualizações da pasta `addon/` em `main` validam o GMA e atualizam o item configurado. PRs apenas validam o pacote.

Para incluir música, use `make music URL=...` e `make music-verify`. A playlist e os arquivos de áudio são versionados juntos.

## Estrutura

| Caminho | Conteúdo |
| --- | --- |
| `addon/lua/sherlockhns_client/` | Código do cliente: interface, menu, HUD, câmera, resultados, partner, painel de admin |
| `addon/materials/`, `addon/sound/`, `addon/resource/` | Assets que os jogadores recebem pela Workshop |
| `tests/` | Testes em Lua (`*_test.lua`), o runner `run.py` e os scripts de UI (`validate_ui.py`, `test_ui_geometry.py`) |
| `tools/`, `Makefile` | Ferramentas da playlist de música (`make music`, `make music-verify`) |
| `.github/workflows/` | `publish-workshop.yml` (publica o item) e `tests.yml` (testes) |

## Testes

```bash
python -m pip install lupa
python tests/run.py        # testes em Lua com o motor do GMod simulado
```

`tests/ui_geometry_test.lua` é pulado pelo runner: ele depende de `tests/test_ui_geometry.py` (e de um Garry's Mod
instalado no Windows, como `tests/validate_ui.py`). Os testes simulados **não substituem** conferir a mudança no jogo.

## Branches

| Branch | Uso |
| --- | --- |
| `main` | Versão publicada no Workshop |
| `feat/*`, `fix/*`, `docs/*` | Uma mudança por branch, aberta a partir da `main` |
| `claude/*`, `codex/*` | Branches de trabalho de assistentes; viram PR e são apagadas depois de mescladas |
