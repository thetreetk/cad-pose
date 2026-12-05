//! One light look: gray ground, white rounded cards, one accent color.
//! Colors are the tokens in docs/design/README.md.

use egui::{Color32, CornerRadius, Frame, Margin, Stroke};

pub const ACCENT: Color32 = Color32::from_rgb(0x3b, 0x5b, 0xdb);
pub const ACCENT_SOFT: Color32 = Color32::from_rgb(0xe7, 0xec, 0xfb);
pub const GROUND: Color32 = Color32::from_rgb(0xe9, 0xe9, 0xee);
pub const CARD: Color32 = Color32::WHITE;
pub const FIELD: Color32 = Color32::from_rgb(0xf4, 0xf4, 0xf7);
pub const LINE: Color32 = Color32::from_rgb(0xe2, 0xe2, 0xe8);
pub const INK: Color32 = Color32::from_rgb(0x1d, 0x1d, 0x1f);
pub const INK_DIM: Color32 = Color32::from_rgb(0x5c, 0x5c, 0x63);
pub const GREEN: Color32 = Color32::from_rgb(0x1a, 0x7f, 0x4b);
pub const RED: Color32 = Color32::from_rgb(0xc4, 0x1e, 0x2a);

pub fn apply(ctx: &egui::Context) {
    ctx.set_theme(egui::Theme::Light);
    ctx.global_style_mut(|s| {
        s.spacing.item_spacing = egui::vec2(8.0, 8.0);
        s.spacing.button_padding = egui::vec2(12.0, 6.0);
        let v = &mut s.visuals;
        v.panel_fill = GROUND;
        v.window_fill = CARD;
        v.extreme_bg_color = FIELD;
        v.widgets.inactive.bg_stroke = Stroke::new(1.0, LINE);
        v.override_text_color = Some(INK);
        v.selection.bg_fill = ACCENT_SOFT;
        v.selection.stroke = Stroke::new(1.0, ACCENT);
        for w in [
            &mut v.widgets.inactive,
            &mut v.widgets.hovered,
            &mut v.widgets.active,
            &mut v.widgets.open,
        ] {
            w.corner_radius = CornerRadius::same(8);
        }
    });
}

pub fn bar() -> Frame {
    Frame::new()
        .fill(CARD)
        .inner_margin(Margin::symmetric(8, 6))
        .outer_margin(Margin::same(12))
        .corner_radius(CornerRadius::same(12))
        .stroke(Stroke::new(1.0, LINE))
}

pub fn page() -> Frame {
    Frame::new()
        .fill(GROUND)
        .inner_margin(Margin::symmetric(24, 12))
}

pub fn card() -> Frame {
    Frame::new()
        .fill(CARD)
        .inner_margin(Margin::same(14))
        .corner_radius(CornerRadius::same(14))
        .stroke(Stroke::new(1.0, LINE))
}
