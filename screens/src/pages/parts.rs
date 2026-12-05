//! Parts list with each part's ports.

use egui_extras::{Column, TableBuilder};

use crate::api::{Api, Fetch, Part};

#[derive(Default)]
pub struct Parts {
    list: Option<Fetch<Vec<Part>>>,
}

impl Parts {
    pub fn ui(&mut self, ui: &mut egui::Ui, api: &Api) {
        ui.heading("Parts");
        let list = self
            .list
            .get_or_insert_with(|| api.get(ui.ctx(), "/api/parts"));
        let Some(parts) = super::ready(ui, list) else {
            return;
        };
        crate::style::card().show(ui, |ui| {
            TableBuilder::new(ui)
                .striped(true)
                .column(Column::auto().at_least(120.0))
                .column(Column::remainder().at_least(160.0))
                .column(Column::auto().at_least(80.0))
                .column(Column::auto().at_least(80.0))
                .column(Column::remainder())
                .header(24.0, |mut h| {
                    for title in ["SKU", "Name", "Category", "Cost", "Ports"] {
                        h.col(|ui| {
                            ui.strong(title);
                        });
                    }
                })
                .body(|mut body| {
                    for p in &parts {
                        body.row(22.0, |mut row| {
                            row.col(|ui| {
                                ui.monospace(&p.sku);
                            });
                            row.col(|ui| {
                                ui.label(&p.name);
                            });
                            row.col(|ui| {
                                ui.label(&p.category);
                            });
                            row.col(|ui| {
                                ui.label(format!("{} / {}", p.cost, p.unit));
                            });
                            row.col(|ui| {
                                ui.label(ports_text(p));
                            });
                        });
                    }
                });
        });
    }
}

fn ports_text(p: &Part) -> String {
    p.ports
        .iter()
        .map(|x| format!("{} {} {} {}", x.name, x.size, x.thread, x.gender))
        .collect::<Vec<_>>()
        .join(", ")
}
