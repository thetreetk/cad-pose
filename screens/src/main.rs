//! Desktop window for development; WebAssembly in the browser.

#[cfg(not(target_arch = "wasm32"))]
fn main() -> eframe::Result {
    env_logger::init();
    let api = std::env::var("CADPOSE_API").unwrap_or_else(|_| "http://localhost:8000".to_owned());
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_inner_size([1280.0, 800.0])
            .with_min_inner_size([720.0, 480.0]),
        ..Default::default()
    };
    eframe::run_native(
        "cad-pose",
        options,
        Box::new(move |cc| Ok(Box::new(cadpose_screens::App::new(cc, api)))),
    )
}

#[cfg(target_arch = "wasm32")]
fn main() {
    use eframe::wasm_bindgen::JsCast as _;

    eframe::WebLogger::init(log::LevelFilter::Info).ok();
    wasm_bindgen_futures::spawn_local(async {
        let window = web_sys::window().expect("no window");
        let document = window.document().expect("no document");
        // The backend serves the screens and /api from the same origin.
        let api = window.location().origin().unwrap_or_default();
        let canvas = document
            .get_element_by_id("app")
            .expect("no #app canvas")
            .dyn_into::<web_sys::HtmlCanvasElement>()
            .expect("#app is not a canvas");
        let result = eframe::WebRunner::new()
            .start(
                canvas,
                eframe::WebOptions::default(),
                Box::new(move |cc| Ok(Box::new(cadpose_screens::App::new(cc, api)))),
            )
            .await;
        if let Some(loading) = document.get_element_by_id("loading") {
            match result {
                Ok(()) => loading.remove(),
                Err(err) => {
                    loading.set_inner_html("Did not start. See the browser console.");
                    panic!("eframe did not start: {err:?}");
                }
            }
        }
    });
}
