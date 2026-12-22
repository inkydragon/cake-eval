///|
async test "CLI embeds the frontend sources verbatim" {
  for
    (file, data) in [
      ("home.html", home_template),
      ("report.html", report_template),
      ("report.css", report_styles),
      ("common.css", styles),
      ("common.js", common_script),
      ("report.js", report_script),
      ("index.css", home_styles),
      ("index.js", home_script),
      ("local.js", interactions),
    ] {
    assert_eq(
      data.trim(),
      @fs.read_text("src/internal/report/assets/" + file).trim(),
    )
  }
}
