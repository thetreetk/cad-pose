pub mod estimate;
pub mod parts;

/// Shows a fetch that is still waiting or failed. `Some` when it is done.
pub fn ready<T: Clone>(ui: &mut egui::Ui, fetch: &crate::api::Fetch<T>) -> Option<T> {
    match fetch.result() {
        None => {
            ui.spinner();
            None
        }
        Some(Err(e)) => {
            ui.colored_label(crate::style::RED, e);
            None
        }
        Some(Ok(v)) => Some(v),
    }
}
