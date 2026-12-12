from pathlib import Path
from lupa import LuaRuntime
source = Path('tests/hitbox_preview_test.lua').read_text(encoding='utf-8-sig')
source = source.replace('-- PRODUCTION_SOURCE', Path('addon/lua/sherlockhns_client/cl_hitbox_preview.lua').read_text(encoding='utf-8-sig'))
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(source)
