// SPDX-License-Identifier: GPL-3.0-or-later
use std::fmt::Write;
pub fn string(input: &str) -> String {
    let mut out = String::from("\"");
    for c in input.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if c.is_control() => { let _ = write!(out, "\\u{:04x}", c as u32); }
            c => out.push(c),
        }
    }
    out.push('"');
    out
}
pub fn percent(value: Option<f64>) -> String {
    value.filter(|v| v.is_finite()).map(|v| format!("{:.1}",v.clamp(0.0,100.0))).unwrap_or_else(||"null".into())
}
pub fn number(value: Option<f64>) -> String {
    value.filter(|v| v.is_finite() && *v >= 0.0).map(|v| format!("{v:.1}")).unwrap_or_else(||"null".into())
}
#[cfg(test)] mod tests {
    use super::*;
    #[test] fn escapes_control_and_unicode() { assert_eq!(string("а\"\\\n\t"),"\"а\\\"\\\\\\n\\t\""); }
    #[test] fn invalid_numbers_not_json_nan() { assert_eq!(percent(Some(f64::NAN)),"null"); assert_eq!(percent(Some(110.0)),"100.0"); assert_eq!(number(Some(-1.0)),"null"); }
}
