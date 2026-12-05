//! Quick estimate: how many of each assembly, how long the run, how many corners.

use std::collections::BTreeMap;

use crate::api::{self, Api, Assembly, Fetch};

pub struct Estimate {
    assemblies: Option<Fetch<Vec<Assembly>>>,
    counts: BTreeMap<i64, u32>,
    run_length: String,
    corners: u32,
    margin_pct: String,
    result: Option<Fetch<api::Estimate>>,
}

impl Default for Estimate {
    fn default() -> Self {
        Self {
            assemblies: None,
            counts: BTreeMap::new(),
            run_length: "0".into(),
            corners: 0,
            margin_pct: "10".into(),
            result: None,
        }
    }
}

impl Estimate {
    pub fn ui(&mut self, ui: &mut egui::Ui, api: &Api) {
        ui.heading("Quick estimate");
        let fetch = self
            .assemblies
            .get_or_insert_with(|| api.get(ui.ctx(), "/api/assemblies"));
        let Some(list) = super::ready(ui, fetch) else {
            return;
        };
        crate::style::card().show(ui, |ui| {
            egui::Grid::new("estimate").num_columns(2).show(ui, |ui| {
                for a in &list {
                    ui.label(&a.name);
                    ui.add(
                        egui::DragValue::new(self.counts.entry(a.assembly_id).or_default())
                            .range(0..=999),
                    );
                    ui.end_row();
                }
                ui.label("Run length");
                ui.add(egui::TextEdit::singleline(&mut self.run_length).desired_width(80.0));
                ui.end_row();
                ui.label("Corners");
                ui.add(egui::DragValue::new(&mut self.corners).range(0..=999));
                ui.end_row();
                ui.label("Safety margin %");
                ui.add(egui::TextEdit::singleline(&mut self.margin_pct).desired_width(80.0));
                ui.end_row();
            });
            if ui.button("Price it").clicked() {
                self.result = Some(api.post(ui.ctx(), "/api/estimate", &self.body()));
            }
        });
        if let Some(fetch) = &self.result
            && let Some(e) = super::ready(ui, fetch)
        {
            crate::style::card().show(ui, |ui| {
                egui::Grid::new("estimate_out")
                    .num_columns(2)
                    .show(ui, |ui| {
                        for (k, v) in [
                            ("Units", &e.units),
                            ("Run", &e.run),
                            ("Corners", &e.corners),
                            ("Subtotal", &e.subtotal),
                            ("Margin", &e.margin),
                        ] {
                            ui.label(k);
                            ui.label(v);
                            ui.end_row();
                        }
                        ui.strong("Total");
                        ui.strong(&e.total);
                        ui.end_row();
                    });
            });
        }
    }

    fn body(&self) -> serde_json::Value {
        let assemblies: BTreeMap<String, String> = self
            .counts
            .iter()
            .filter(|(_, n)| **n > 0)
            .map(|(id, n)| (id.to_string(), n.to_string()))
            .collect();
        serde_json::json!({
            "assemblies": assemblies,
            "run_length": self.run_length.trim(),
            "corners": self.corners,
            "margin": percent_to_fraction(&self.margin_pct),
        })
    }
}

/// "10" -> "0.10". Left as typed when it is not a plain number, so the
/// backend rejects it and the reason shows on screen.
fn percent_to_fraction(text: &str) -> String {
    let t = text.trim();
    match t.split_once('.') {
        _ if t.is_empty() => "0".into(),
        _ if !t.chars().all(|c| c.is_ascii_digit() || c == '.') => t.into(),
        Some((whole, frac)) => format!("{}{}", shift(whole), frac),
        None => shift(t),
    }
}

/// Moves the decimal point two places left without floats: "7" -> "0.07".
fn shift(whole: &str) -> String {
    let digits = format!("{whole:0>3}");
    let (head, tail) = digits.split_at(digits.len() - 2);
    format!(
        "{}.{tail}",
        head.trim_start_matches('0').to_owned().max("0".into())
    )
}

#[cfg(test)]
mod tests {
    use super::percent_to_fraction as f;

    #[test]
    fn percent() {
        assert_eq!(f("10"), "0.10");
        assert_eq!(f("7"), "0.07");
        assert_eq!(f("100"), "1.00");
        assert_eq!(f("12.5"), "0.125");
        assert_eq!(f(""), "0");
        assert_eq!(f("abc"), "abc");
    }
}
