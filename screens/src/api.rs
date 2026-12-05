//! Talks to the backend. Screens show what it returns and never do price math.

use std::sync::{Arc, Mutex};

use serde::Deserialize;
use serde::de::DeserializeOwned;

/// One request, in flight or done. Poll it from the UI each frame.
pub struct Fetch<T> {
    slot: Arc<Mutex<Option<Result<T, String>>>>,
}

impl<T: Clone> Fetch<T> {
    /// `None` while waiting.
    pub fn result(&self) -> Option<Result<T, String>> {
        self.slot.lock().ok().and_then(|s| s.clone())
    }
}

#[derive(Clone)]
pub struct Api {
    base: String,
}

impl Api {
    pub fn new(base: impl Into<String>) -> Self {
        Self {
            base: base.into().trim_end_matches('/').to_owned(),
        }
    }

    pub fn base(&self) -> &str {
        &self.base
    }

    pub fn get<T: DeserializeOwned + Send + 'static>(
        &self,
        ctx: &egui::Context,
        path: &str,
    ) -> Fetch<T> {
        send(ctx, ehttp::Request::get(format!("{}{path}", self.base)))
    }

    pub fn post<T: DeserializeOwned + Send + 'static>(
        &self,
        ctx: &egui::Context,
        path: &str,
        body: &serde_json::Value,
    ) -> Fetch<T> {
        match ehttp::Request::post_json(format!("{}{path}", self.base), body) {
            Ok(req) => send(ctx, req),
            Err(e) => Fetch {
                slot: Arc::new(Mutex::new(Some(Err(e.to_string())))),
            },
        }
    }
}

fn send<T: DeserializeOwned + Send + 'static>(
    ctx: &egui::Context,
    req: ehttp::Request,
) -> Fetch<T> {
    let slot = Arc::new(Mutex::new(None));
    let out = Arc::clone(&slot);
    let ctx = ctx.clone();
    ehttp::fetch(req, move |res| {
        let parsed = match res {
            Ok(r) if r.ok => {
                serde_json::from_slice::<T>(&r.bytes).map_err(|e| format!("bad reply: {e}"))
            }
            Ok(r) => Err(format!("{} {}", r.status, r.text().unwrap_or_default())),
            Err(e) => Err(format!("can't reach the backend: {e}")),
        };
        if let Ok(mut s) = out.lock() {
            *s = Some(parsed);
        }
        ctx.request_repaint();
    });
    Fetch { slot }
}

// Reply shapes. The backend's /docs page is the source of truth.
// Money and quantities arrive as decimal strings and are shown as given.

#[derive(Clone, Debug, Deserialize)]
pub struct Health {
    pub ok: bool,
    pub version: String,
}

#[derive(Clone, Debug, Deserialize)]
pub struct Port {
    pub name: String,
    pub size: String,
    pub thread: String,
    pub gender: String,
}

#[derive(Clone, Debug, Deserialize)]
pub struct Part {
    pub part_id: i64,
    pub sku: String,
    pub name: String,
    pub category: String,
    pub unit: String,
    pub cost: String,
    #[serde(default)]
    pub ports: Vec<Port>,
}

#[derive(Clone, Debug, Deserialize)]
pub struct Assembly {
    pub assembly_id: i64,
    pub name: String,
    pub labor_hours: String,
}

#[derive(Clone, Debug, Deserialize)]
pub struct Estimate {
    pub units: String,
    pub run: String,
    pub corners: String,
    pub subtotal: String,
    pub margin: String,
    pub total: String,
}
