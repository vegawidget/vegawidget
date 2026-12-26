run_js_json <- function(js_code) {
  if (requireNamespace("V8", quietly = TRUE)) {
    ctx <- V8::v8()
    ctx$eval(js_code)
    return(jsonlite::fromJSON(ctx$get("__result"), simplifyVector = FALSE))
  }

  node_bin <- Sys.which("node")
  if (nzchar(node_bin)) {
    tmp <- tempfile(fileext = ".js")
    on.exit(unlink(tmp), add = TRUE)
    writeLines(
      c(js_code, "console.log(__result);"),
      tmp
    )
    out <- system2(node_bin, shQuote(tmp), stdout = TRUE)
    return(jsonlite::fromJSON(paste(out, collapse = "\n"), simplifyVector = FALSE))
  }

  skip("Neither V8 nor node is available to evaluate widget JavaScript")
}

test_that("widget bindings implement renderError and clearError without hiding el", {
  widgets <- vega_version_all()[["widget"]]

  for (widget in widgets) {
    js_path <- system.file(
      "htmlwidgets",
      paste0("vegawidget-", widget, ".js"),
      package = "vegawidget"
    )
    expect_true(nzchar(js_path) && file.exists(js_path))

    widget_src <- paste(readLines(js_path, warn = FALSE), collapse = "\n")
    widget_name <- paste0("vegawidget-", widget)

    harness <- paste(
      "var __registered = {};",
      "var HTMLWidgets = {",
      "  shinyMode: false,",
      "  widget: function(defn) { __registered[defn.name] = defn; }",
      "};",
      widget_src,
      sprintf("var defn = __registered[%s];", jsonlite::toJSON(widget_name, auto_unbox = TRUE)),
      "function makeEl(initialClass) {",
      "  var classes = initialClass.split(/\\s+/).filter(Boolean);",
      "  var el = {",
      "    style: { visibility: 'hidden' },",
      "    textContent: 'chart content',",
      "    get className() { return classes.join(' '); },",
      "    set className(val) { classes = String(val).split(/\\s+/).filter(Boolean); },",
      "    classList: {",
      "      contains: function(c) { return classes.indexOf(c) !== -1; },",
      "      add: function() {",
      "        for (var i = 0; i < arguments.length; i++) {",
      "          if (classes.indexOf(arguments[i]) === -1) classes.push(arguments[i]);",
      "        }",
      "      },",
      "      remove: function() {",
      "        for (var i = 0; i < arguments.length; i++) {",
      "          var idx = classes.indexOf(arguments[i]);",
      "          if (idx !== -1) classes.splice(idx, 1);",
      "        }",
      "      }",
      "    }",
      "  };",
      "  return el;",
      "}",
      "var out = { hasRenderError: typeof (defn && defn.renderError) === 'function', hasClearError: typeof (defn && defn.clearError) === 'function' };",
      "if (out.hasRenderError && out.hasClearError) {",
      sprintf("  var el1 = makeEl('%s html-widget html-widget-output vega-embed has-actions');", widget_name),
      "  defn.renderError(el1, { message: 'hey', type: null });",
      "  out.err1 = { display: el1.style.display || '', visibility: el1.style.visibility, className: el1.className, text: el1.textContent };",
      "  defn.renderError(el1, { message: 'need data', type: ['validation'] });",
      "  out.err2 = { className: el1.className, text: el1.textContent };",
      "  defn.clearError(el1);",
      "  out.cleared = { className: el1.className, text: el1.textContent };",
      sprintf("  var el2 = makeEl('%s html-widget html-widget-output vega-embed');", widget_name),
      "  defn.renderError(el2, { message: '', type: ['validation', 'silent'] });",
      "  out.emptyErr = { display: el2.style.display || '', className: el2.className, text: el2.textContent };",
      sprintf("  var el3 = makeEl('%s html-widget html-widget-output');", widget_name),
      "  defn.clearError(el3);",
      "  out.clearNoErr = { text: el3.textContent };",
      "}",
      "var __result = JSON.stringify(out);",
      sep = "\n"
    )

    res <- run_js_json(harness)

    expect_true(res$hasRenderError, info = widget_name)
    expect_true(res$hasClearError, info = widget_name)

    expect_false(identical(res$err1$display, "none"), info = widget_name)
    expect_identical(res$err1$visibility, "inherit", info = widget_name)
    expect_match(res$err1$className, "\\bshiny-output-error\\b", info = widget_name)
    expect_false(grepl("\\bvega-embed\\b", res$err1$className), info = widget_name)
    expect_false(grepl("\\bhas-actions\\b", res$err1$className), info = widget_name)
    expect_identical(res$err1$text, "hey", info = widget_name)

    expect_match(res$err2$className, "\\bshiny-output-error-validation\\b", info = widget_name)
    expect_identical(res$err2$text, "need data", info = widget_name)

    expect_false(grepl("shiny-output-error", res$cleared$className), info = widget_name)
    expect_identical(res$cleared$text, "", info = widget_name)

    expect_false(identical(res$emptyErr$display, "none"), info = widget_name)
    expect_false(grepl("shiny-output-error", res$emptyErr$className), info = widget_name)
    expect_identical(res$emptyErr$text, "", info = widget_name)

    expect_identical(res$clearNoErr$text, "chart content", info = widget_name)
  }
})
