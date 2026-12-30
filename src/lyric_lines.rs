// SPDX-License-Identifier: GPL-3.0-only
//! Adapted timestamp parser from Smooth 0.7.1 crates/core/src/lyrics.rs. User-selected LRC only.
#[derive(Clone, Debug, PartialEq)]
pub struct Line {
    /// Seconds from the start.
    pub at: f64,
    /// Empty while nobody sings.
    pub text: String,
}
/// Seconds in `mm:ss`, `mm:ss.xx` or `mm:ss:xx`.
fn time(s: &str) -> Option<f64> {
    let (m, rest) = s.split_once(':')?;
    let m: u32 = m.trim().parse().ok()?;
    let s: f64 = rest.trim().replacen(':', ".", 1).parse().ok()?;
    (s.is_finite() && (0.0..60.0).contains(&s)).then_some(m as f64 * 60.0 + s)
}
/// Lines like `[01:02.50] words`, with several times in front if they are sung again.
pub fn parse(lrc: &str) -> Vec<Line> {
    let (mut out, mut offset) = (vec![], 0.0);
    for l in lrc.lines() {
        let (mut rest, mut times) = (l.trim(), vec![]);
        while let Some((tag, after)) = rest.strip_prefix('[').and_then(|r| r.split_once(']')) {
            if let Some(t) = time(tag) {
                times.push(t);
            } else if let Some(ms) = tag.strip_prefix("offset:").and_then(|o| o.trim().parse::<i32>().ok()) {
                offset = ms as f64 / 1000.0;
            } else {
                break;
            }
            rest = after.trim_start();
        }
        out.extend(times.into_iter().map(|at| Line { at, text: rest.trim().to_string() }));
    }
    // A positive offset means the words come sooner.
    out.iter_mut().for_each(|l| l.at = (l.at - offset).max(0.0));
    out.sort_by(|a, b| a.at.total_cmp(&b.at));
    out
}

/// The line at `t`, unless the first one is still to come.
pub fn line_at(lines: &[Line], t: f64) -> Option<usize> {
    lines.partition_point(|l| l.at <= t).checked_sub(1)
}


#[cfg(test)] mod tests { use super::*; #[test] fn offset_repeats() { let x=parse("[offset:500]\n[00:02.00][00:03.00]synthetic"); assert_eq!(x[0].at,1.5); assert_eq!(x[1].at,2.5); assert_eq!(line_at(&x,2.0),Some(0)); } }
