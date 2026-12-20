use mlua::prelude::*;
fn main() -> LuaResult<()> {
    let args: Vec<String> = std::env::args().collect();
    let lua = Lua::new();
    let src = std::fs::read_to_string(&args[1]).expect("read");
    let argv = lua.create_table()?;
    for (i,a) in args.iter().skip(2).enumerate() { argv.set(i+1, a.as_str())?; }
    lua.globals().set("arg", argv)?;
    // os.clock and io-lite: provide writefile(path, string) and readfile(path)
    let wf = lua.create_function(|_, (p, s): (String, LuaString)| { std::fs::write(p, s.as_bytes()).map_err(LuaError::external) })?;
    lua.globals().set("writefile", wf)?;
    let rf = lua.create_function(|_, p: String| { std::fs::read_to_string(p).map_err(LuaError::external) })?;
    lua.globals().set("readfile", rf)?;
    let clock = std::time::Instant::now();
    let c = lua.create_function(move |_, ()| Ok(clock.elapsed().as_secs_f64()))?;
    lua.globals().set("clock", c)?;
    lua.load(&src).set_name(&args[1]).exec()
}
