#!/usr/bin/env python3
"""Roda os testes de tests/*_test.lua sem o Garry's Mod, usando LuaJIT (pip install lupa).

Cada teste recebe FILES: o código de addon/lua já compilado, por caminho relativo à raiz do repositório
(ex.: FILES["addon/lua/sherlockhns_client/cl_camera.lua"]). Uso: python3 tests/run.py [arquivo_test.lua ...]
Os scripts Python de tests/ (validate_ui.py etc.) dependem do Garry's Mod instalado no Windows e ficam de fora.
"""
import glob
import os
import sys

from lupa import luajit21 as lj

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main(argv):
    os.chdir(ROOT)
    tests = argv or sorted(glob.glob(os.path.join(ROOT, "tests", "*_test.lua")))
    failed = 0
    for path in tests:
        lua = lj.LuaRuntime(unpack_returned_tuples=True)
        files = lua.table()
        loader = lua.eval(
            "function(src, name, files, key) local f, err = loadstring(src, name) "
            "if not f then error(err) end files[key] = f end"
        )
        for sub in ("addon/lua",):
            for src_path in glob.glob(os.path.join(ROOT, sub, "**", "*.lua"), recursive=True):
                key = os.path.relpath(src_path, ROOT).replace(os.sep, "/")
                with open(src_path, encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
                try:
                    loader(text, "@" + key, files, key)
                except lj.LuaError:
                    continue  # sintaxe só do GMod (continue, !=): o teste não carrega esse arquivo
        lua.globals().FILES = files
        run = lua.eval(
            "function(src, name) local f, err = loadstring(src, name) if not f then return tostring(err) end "
            "local ok, e = pcall(f) if ok then return '' end return tostring(e) end"
        )
        with open(path, encoding="utf-8") as fh:
            source = fh.read()
        if "PRODUCTION_SOURCE" in source:
            print(f"skip  {os.path.basename(path)}: precisa de test_ui_geometry.py (injeta o código real)")
            continue
        err = run(source, "@" + os.path.relpath(path, ROOT).replace(os.sep, "/"))
        name = os.path.basename(path)
        if err == "" or err.startswith("OK"):
            print(f"ok    {name}")
        else:
            failed += 1
            print(f"FAIL  {name}: {err}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
