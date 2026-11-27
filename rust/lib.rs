use serde::{Deserialize, Serialize};
use std::{
    collections::{HashMap, HashSet},
    ffi::{CStr, CString, c_char, c_void},
};
use unicode_normalization::{UnicodeNormalization, char::is_combining_mark};

#[derive(Deserialize)]
struct Command {
    id: String,
    title: String,
    path: String,
    #[serde(default)]
    vector: Vec<f32>,
}
struct Indexed {
    command: Command,
    title: String,
    text: String,
}
#[derive(Default)]
pub struct Engine {
    commands: Vec<Indexed>,
    positions: HashMap<String, usize>,
}
#[derive(Deserialize)]
struct Query {
    query: String,
    #[serde(default)]
    vector: Vec<f32>,
    #[serde(default)]
    favorites: HashSet<String>,
    #[serde(default)]
    recents: HashSet<String>,
    #[serde(default)]
    limit: Option<usize>,
}
#[derive(Serialize, Debug)]
struct Hit {
    id: String,
    score: f32,
    semantic: bool,
}

fn normalize(s: &str) -> String {
    s.nfd()
        .filter(|c| !is_combining_mark(*c))
        .flat_map(char::to_lowercase)
        .collect()
}
fn unit(v: &mut [f32]) {
    let n = v.iter().map(|x| x * x).sum::<f32>().sqrt();
    if n > 0.0 {
        for x in v {
            *x /= n;
        }
    }
}
fn lexical(q: &str, title: &str, text: &str) -> f32 {
    if q.is_empty() {
        return 0.0;
    }
    if q == title {
        return 120.0;
    }
    if title.starts_with(q) {
        return 100.0;
    }
    if title.contains(q) {
        return 85.0;
    }
    if q.split_whitespace().all(|t| text.contains(t)) {
        return 70.0;
    }
    let mut chars = title.chars();
    for c in q.chars().filter(|c| !c.is_whitespace()) {
        if !chars.any(|t| t == c) {
            return 0.0;
        }
    }
    45.0 + 15.0 * q.chars().count() as f32 / title.chars().count().max(1) as f32
}
impl Engine {
    fn index(&mut self, commands: Vec<Command>) {
        self.commands = commands
            .into_iter()
            .map(|mut command| {
                unit(&mut command.vector);
                let title = normalize(&command.title);
                let text = format!("{} {}", title, normalize(&command.path));
                Indexed {
                    command,
                    title,
                    text,
                }
            })
            .collect();
        self.positions = self
            .commands
            .iter()
            .enumerate()
            .map(|(i, c)| (c.command.id.clone(), i))
            .collect();
    }
    fn set_vector(&mut self, id: &str, vector: &[f32]) {
        if let Some(&position) = self.positions.get(id) {
            self.commands[position].command.vector = vector.to_vec();
            unit(&mut self.commands[position].command.vector);
        }
    }
    fn search(&self, mut query: Query) -> Vec<Hit> {
        let q = normalize(query.query.trim());
        unit(&mut query.vector);
        let mut hits: Vec<_> = self
            .commands
            .iter()
            .filter_map(|c| {
                let lex = lexical(&q, &c.title, &c.text);
                let sim = if query.vector.len() == c.command.vector.len() && q.chars().count() > 2 {
                    query
                        .vector
                        .iter()
                        .zip(&c.command.vector)
                        .map(|(a, b)| a * b)
                        .sum::<f32>()
                } else {
                    0.0
                };
                if !q.is_empty() && lex == 0.0 && sim <= 0.48 {
                    return None;
                }
                let bonus = if query.favorites.contains(&c.command.id) {
                    5.0
                } else {
                    0.0
                } + if query.recents.contains(&c.command.id) {
                    3.0
                } else {
                    0.0
                };
                let score = if q.is_empty() {
                    bonus
                } else {
                    lex.max(if sim > 0.48 { sim * 55.0 } else { 0.0 }) + bonus
                };
                Some((
                    Hit {
                        id: c.command.id.clone(),
                        score,
                        semantic: !q.is_empty() && lex == 0.0,
                    },
                    &c.title,
                ))
            })
            .collect();
        hits.sort_by(|a, b| {
            b.0.score
                .total_cmp(&a.0.score)
                .then_with(|| a.1.cmp(b.1))
                .then_with(|| a.0.id.cmp(&b.0.id))
        });
        hits.into_iter()
            .take(query.limit.unwrap_or(usize::MAX))
            .map(|h| h.0)
            .collect()
    }
}

// All pointers originate in the native bridge. A serial worker owns each engine.
#[unsafe(no_mangle)]
pub extern "C" fn luma_create() -> *mut c_void {
    Box::into_raw(Box::new(Engine::default())).cast()
}
/// # Safety
/// The pointer must be null or a live engine returned by `luma_create`, used exclusively and freed once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn luma_destroy(engine: *mut c_void) {
    if !engine.is_null() {
        unsafe { drop(Box::from_raw(engine.cast::<Engine>())) };
    }
}
unsafe fn decode<T: serde::de::DeserializeOwned>(json: *const c_char) -> Option<T> {
    if json.is_null() {
        return None;
    }
    serde_json::from_slice(unsafe { CStr::from_ptr(json) }.to_bytes()).ok()
}
/// # Safety
/// The engine must be live and exclusively owned. JSON must be null or a valid NUL-terminated string for the duration of the call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn luma_index(engine: *mut c_void, json: *const c_char) -> i32 {
    let Some(engine) = (unsafe { engine.cast::<Engine>().as_mut() }) else {
        return 0;
    };
    let Some(commands) = (unsafe { decode(json) }) else {
        return 0;
    };
    engine.index(commands);
    1
}
/// # Safety
/// Engine must be exclusively owned, id must be NUL-terminated, and vector must contain length valid floats.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn luma_set_vector(
    engine: *mut c_void,
    id: *const c_char,
    vector: *const f32,
    length: usize,
) {
    if engine.is_null() || id.is_null() || vector.is_null() || length == 0 || length > 4096 {
        return;
    }
    let engine = unsafe { &mut *engine.cast::<Engine>() };
    let Ok(id) = (unsafe { CStr::from_ptr(id) }).to_str() else {
        return;
    };
    let vector = unsafe { std::slice::from_raw_parts(vector, length) };
    if vector.iter().all(|v| v.is_finite()) {
        engine.set_vector(id, vector);
    }
}
/// # Safety
/// The engine must be live and not concurrently mutated. JSON must be null or a valid NUL-terminated string. Free the result with `luma_string_free`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn luma_search(engine: *mut c_void, json: *const c_char) -> *mut c_char {
    let Some(engine) = (unsafe { engine.cast::<Engine>().as_ref() }) else {
        return std::ptr::null_mut();
    };
    let Some(query) = (unsafe { decode(json) }) else {
        return std::ptr::null_mut();
    };
    serde_json::to_string(&engine.search(query))
        .ok()
        .and_then(|s| CString::new(s).ok())
        .map_or(std::ptr::null_mut(), CString::into_raw)
}
/// # Safety
/// The pointer must be null or a string returned by `luma_search`, and must be freed only once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn luma_string_free(string: *mut c_char) {
    if !string.is_null() {
        unsafe { drop(CString::from_raw(string)) };
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn command(id: &str, title: &str, vector: Vec<f32>) -> Command {
        Command {
            id: id.into(),
            title: title.into(),
            path: "File".into(),
            vector,
        }
    }
    #[test]
    fn incremental_vectors_preserve_instant_text_search() {
        let mut engine = Engine::default();
        engine.index(vec![
            command("save", "Save Document", vec![]),
            command("zoom", "Zoom In", vec![]),
        ]);
        assert_eq!(engine.search(query("save"))[0].id, "save");
        engine.set_vector("save", &[3.0, 0.0]);
        engine.set_vector("zoom", &[0.0, 2.0]);
        let mut meaning = query("store my work");
        meaning.vector = vec![1.0, 0.0];
        assert_eq!(engine.search(meaning)[0].id, "save");
        assert_eq!(engine.search(query("zoom"))[0].id, "zoom");
    }
    fn query(text: &str) -> Query {
        Query {
            query: text.into(),
            vector: vec![],
            favorites: HashSet::new(),
            recents: HashSet::new(),
            limit: None,
        }
    }
    #[test]
    fn exact_prefix_fuzzy_order() {
        let mut e = Engine::default();
        e.index(vec![
            command("1", "Copy", vec![]),
            command("2", "Copy Style", vec![]),
            command("3", "Create Open Project Year", vec![]),
        ]);
        assert_eq!(
            e.search(query("copy"))
                .iter()
                .map(|h| h.id.as_str())
                .collect::<Vec<_>>(),
            vec!["1", "2", "3"]
        );
    }
    #[test]
    fn semantic_and_mismatched_vectors() {
        let mut e = Engine::default();
        e.index(vec![
            command("1", "Save", vec![2.0, 0.0]),
            command("2", "Zoom", vec![0.0, 1.0]),
            command("3", "Other", vec![1.0]),
        ]);
        let mut q = query("store document");
        q.vector = vec![1.0, 0.0];
        let hits = e.search(q);
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].id, "1");
        assert!(hits[0].semantic);
    }
    #[test]
    fn unicode_and_multitoken() {
        assert_eq!(normalize("RÉSUMÉ"), "resume");
        assert_eq!(lexical("file pdf", "export pdf", "export pdf file"), 70.0);
        assert_eq!(lexical("xyz", "copy", "copy edit"), 0.0);
    }
    #[test]
    fn favorites_empty_and_replace_index() {
        let mut e = Engine::default();
        e.index(vec![
            command("a", "Alpha", vec![]),
            command("z", "Zulu", vec![]),
        ]);
        let mut q = query("  ");
        q.favorites.insert("z".into());
        assert_eq!(e.search(q)[0].id, "z");
        e.index(vec![]);
        assert!(e.search(query("")).is_empty());
    }
    #[test]
    fn malformed_ffi_is_safe() {
        unsafe {
            let e = luma_create();
            let bad = CString::new("{").unwrap();
            assert_eq!(luma_index(e, bad.as_ptr()), 0);
            assert!(luma_search(e, bad.as_ptr()).is_null());
            luma_destroy(e);
            luma_string_free(std::ptr::null_mut());
        }
    }
    #[test]
    fn benchmark_two_thousand_commands() {
        let mut e = Engine::default();
        e.index(
            (0..2000)
                .map(|i| {
                    command(
                        &i.to_string(),
                        &format!("Export document {i}"),
                        vec![0.1; 512],
                    )
                })
                .collect(),
        );
        let now = std::time::Instant::now();
        for _ in 0..100 {
            let mut q = query("save file");
            q.vector = vec![0.1; 512];
            assert_eq!(e.search(q).len(), 2000);
        }
        eprintln!(
            "2000 commands × 512 dimensions: {:?} per search",
            now.elapsed() / 100
        );
    }
}
