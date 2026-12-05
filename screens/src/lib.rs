//! cad-pose screens: a menu bar, a few pages, and the link to the backend.

pub mod api;
mod pages;
mod style;

use api::{Api, Fetch, Health};

#[derive(Clone, Copy, PartialEq, Eq, Debug, serde::Serialize, serde::Deserialize)]
pub enum Page {
    Parts,
    Estimate,
}

impl Page {
    const MENU: [(Self, &'static str); 2] = [(Self::Parts, "Parts"), (Self::Estimate, "Estimate")];
}

pub struct App {
    api: Api,
    page: Page,
    health: Fetch<Health>,
    parts: pages::parts::Parts,
    estimate: pages::estimate::Estimate,
}

impl App {
    pub fn new(cc: &eframe::CreationContext<'_>, api_base: String) -> Self {
        style::apply(&cc.egui_ctx);
        let api = Api::new(api_base);
        Self {
            health: api.get(&cc.egui_ctx, "/api/health"),
            page: cc
                .storage
                .and_then(|s| eframe::get_value(s, "page"))
                .unwrap_or(Page::Parts),
            parts: pages::parts::Parts::default(),
            estimate: pages::estimate::Estimate::default(),
            api,
        }
    }

    fn menu_bar(&mut self, ui: &mut egui::Ui) {
        ui.horizontal(|ui| {
            ui.label(egui::RichText::new("cad-pose").strong());
            ui.separator();
            for (page, name) in Page::MENU {
                let on = self.page == page;
                let fill = if on {
                    style::ACCENT_SOFT
                } else {
                    egui::Color32::TRANSPARENT
                };
                if ui.add(egui::Button::new(name).fill(fill)).clicked() {
                    self.page = page;
                }
            }
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                let (color, text) = match self.health.result() {
                    None => (style::INK_DIM, "Connecting…".to_owned()),
                    Some(Ok(h)) if h.ok => (style::GREEN, format!("Backend {}", h.version)),
                    Some(Ok(_)) => (style::RED, "Backend not ready".to_owned()),
                    Some(Err(e)) => (style::RED, e),
                };
                ui.label(egui::RichText::new(text).small().color(color))
                    .on_hover_text(self.api.base());
            });
        });
    }
}

impl eframe::App for App {
    fn clear_color(&self, _visuals: &egui::Visuals) -> [f32; 4] {
        egui::Rgba::from(style::GROUND).to_array()
    }

    fn save(&mut self, storage: &mut dyn eframe::Storage) {
        eframe::set_value(storage, "page", &self.page);
    }

    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        egui::Panel::top("menu")
            .frame(style::bar())
            .show(ui, |ui| self.menu_bar(ui));
        egui::CentralPanel::default()
            .frame(style::page())
            .show(ui, |ui| match self.page {
                Page::Parts => self.parts.ui(ui, &self.api),
                Page::Estimate => self.estimate.ui(ui, &self.api),
            });
    }
}
