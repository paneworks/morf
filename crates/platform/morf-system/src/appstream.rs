//! AppStream metainfo: the fields an about dialog shows -- a component's
//! name, developer, summary, licence, links and releases -- each element in
//! the translation that best matches the languages asked for.

use roxmltree::{Document, Node};

/// The XML namespace `xml:lang` lives in.
const XML_NS: &str = "http://www.w3.org/XML/1998/namespace";

/// One `<release>`: its version, date and notes, the description's markup
/// (`<p>`, `<ul>`, `<ol>`, `<li>`, `<em>`, `<code>`) as written.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Release {
    pub version: String,
    pub date: Option<String>,
    pub description: Option<String>,
}

/// A component's about fields; `urls` are `(type, address)` pairs in order.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Component {
    pub id: Option<String>,
    pub name: Option<String>,
    pub summary: Option<String>,
    pub developer_name: Option<String>,
    pub project_license: Option<String>,
    pub urls: Vec<(String, String)>,
    pub releases: Vec<Release>,
}

/// Reads a metainfo document; `languages` are the translations wanted,
/// best first, the untranslated text standing after them.
pub fn parse(xml: &str, languages: &[String]) -> Result<Component, String> {
    let document = Document::parse(xml).map_err(|error| error.to_string())?;
    let root = document.root_element();
    if !root.has_tag_name("component") {
        return Err(format!(
            "<{}> is not an AppStream <component>",
            root.tag_name().name()
        ));
    }
    let developer = child(root, "developer");
    let mut component = Component {
        id: text(child(root, "id")),
        name: translated(root, "name", languages),
        summary: translated(root, "summary", languages),
        developer_name: developer
            .and_then(|node| translated(node, "name", languages))
            .or_else(|| translated(root, "developer_name", languages)),
        project_license: text(child(root, "project_license")),
        ..Component::default()
    };
    for url in root.children().filter(|node| node.has_tag_name("url")) {
        if let (Some(kind), Some(address)) = (url.attribute("type"), text(Some(url))) {
            component.urls.push((kind.to_owned(), address));
        }
    }
    let releases = child(root, "releases")
        .into_iter()
        .flat_map(|node| node.children());
    for release in releases.filter(|node| node.has_tag_name("release")) {
        let description = child(release, "description")
            .map(|node| markup(node, languages))
            .filter(|notes| !notes.is_empty());
        component.releases.push(Release {
            version: release.attribute("version").unwrap_or_default().to_owned(),
            date: release
                .attribute("date")
                .or_else(|| release.attribute("timestamp"))
                .map(str::to_owned),
            description,
        });
    }
    Ok(component)
}

/// The languages the environment asks for, best first, as gettext reads
/// them: `LANGUAGE`'s list, else `LC_ALL`, `LC_MESSAGES` or `LANG`, each
/// widened from `de_DE.UTF-8@euro` to `de_DE@euro`, `de_DE`, `de@euro`, `de`.
pub fn locale_languages() -> Vec<String> {
    let var = |name: &str| std::env::var(name).ok().filter(|value| !value.is_empty());
    let locales: Vec<String> = match var("LANGUAGE") {
        Some(list) => list.split(':').map(str::to_owned).collect(),
        None => var("LC_ALL")
            .or_else(|| var("LC_MESSAGES"))
            .or_else(|| var("LANG"))
            .into_iter()
            .collect(),
    };
    let mut out = Vec::new();
    for variant in locales.iter().flat_map(|locale| variants(locale)) {
        if !out.contains(&variant) {
            out.push(variant);
        }
    }
    out
}

fn variants(locale: &str) -> Vec<String> {
    let (base, modifier) = match locale.split_once('@') {
        Some((base, modifier)) => (base, Some(modifier)),
        None => (locale, None),
    };
    let base = base.split('.').next().unwrap_or(base);
    if base.is_empty() || base == "C" || base == "POSIX" {
        return Vec::new();
    }
    let language = base.split('_').next().unwrap_or(base);
    let mut out = Vec::new();
    for name in [base, language] {
        if let Some(modifier) = modifier {
            out.push(format!("{name}@{modifier}"));
        }
        out.push(name.to_owned());
        if language == base {
            break;
        }
    }
    out
}

fn child<'a, 'input>(node: Node<'a, 'input>, tag: &str) -> Option<Node<'a, 'input>> {
    node.children().find(|child| child.has_tag_name(tag))
}

fn text(node: Option<Node>) -> Option<String> {
    let text: String = node?
        .descendants()
        .filter(Node::is_text)
        .filter_map(|n| n.text())
        .collect();
    let text = text.split_whitespace().collect::<Vec<_>>().join(" ");
    (!text.is_empty()).then_some(text)
}

/// Where `node`'s language stands among those wanted: untranslated after
/// them all, a language not wanted nowhere.
fn rank(node: Node, languages: &[String]) -> Option<usize> {
    match node.attribute((XML_NS, "lang")) {
        None => Some(languages.len()),
        Some(lang) => languages.iter().position(|wanted| wanted == lang),
    }
}

/// The best-ranked of `node`'s `tag` children, as text.
fn translated(node: Node, tag: &str, languages: &[String]) -> Option<String> {
    node.children()
        .filter(|child| child.has_tag_name(tag))
        .filter_map(|child| rank(child, languages).map(|r| (r, child)))
        .min_by_key(|(r, _)| *r)
        .and_then(|(_, child)| text(Some(child)))
}

/// `node`'s element children in the best language any of them has.
fn best_children<'a, 'input>(
    node: Node<'a, 'input>,
    languages: &[String],
) -> Vec<Node<'a, 'input>> {
    let elements: Vec<_> = node.children().filter(Node::is_element).collect();
    let best = elements.iter().filter_map(|n| rank(*n, languages)).min();
    elements
        .into_iter()
        .filter(|n| best.is_some() && rank(*n, languages) == best)
        .collect()
}

/// A description's markup in one language, attributes left out.
fn markup(description: Node, languages: &[String]) -> String {
    let mut out = String::new();
    for node in best_children(description, languages) {
        write_element(node, languages, &mut out);
    }
    out
}

fn write_element(node: Node, languages: &[String], out: &mut String) {
    let tag = node.tag_name().name();
    out.push_str(&format!("<{tag}>"));
    if tag == "ul" || tag == "ol" {
        for item in best_children(node, languages) {
            write_element(item, languages, out);
        }
    } else {
        for child in node.children() {
            if child.is_element() {
                write_element(child, languages, out);
            } else if let Some(text) = child.text() {
                out.push_str(&escape(text));
            }
        }
    }
    out.push_str(&format!("</{tag}>"));
}

fn escape(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

#[cfg(test)]
mod tests;
