///|
fn main {
  let app = @ui.App::new()
  if app.text_system().load_system_fonts() == 0 {
    println("Moonbow: 没有找到系统字体，文字不会显示")
  }
  let options = @host.WindowOptions::new(
    title="Notepad",
    width=900.0,
    height=620.0,
    background=@app.background,
  )
  @host.run(app, options, @app.mount)
}
