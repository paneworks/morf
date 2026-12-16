use super::*;

const METAINFO: &str = r#"<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>org.example.Notes</id>
  <name>Notes</name>
  <name xml:lang="de">Notizen</name>
  <summary>Write things down</summary>
  <summary xml:lang="de_DE">Dinge aufschreiben</summary>
  <developer id="org.example">
    <name>Example &amp; Co</name>
  </developer>
  <project_license>GPL-3.0-or-later</project_license>
  <url type="homepage">https://example.org</url>
  <url type="bugtracker">https://example.org/issues</url>
  <releases>
    <release version="1.2" date="2026-12-01">
      <description>
        <p>Faster &lt;search&gt;.</p>
        <p xml:lang="de">Schnellere Suche.</p>
        <ul><li>One</li><li xml:lang="de">Eins</li></ul>
      </description>
    </release>
    <release version="1.1" date="2026-11-01"/>
  </releases>
</component>"#;

fn langs(list: &[&str]) -> Vec<String> {
    list.iter().map(|s| (*s).to_owned()).collect()
}

#[test]
fn reads_the_untranslated_fields() {
    let component = parse(METAINFO, &[]).unwrap();
    assert_eq!(component.id.as_deref(), Some("org.example.Notes"));
    assert_eq!(component.name.as_deref(), Some("Notes"));
    assert_eq!(component.developer_name.as_deref(), Some("Example & Co"));
    assert_eq!(
        component.project_license.as_deref(),
        Some("GPL-3.0-or-later")
    );
    assert_eq!(
        component.urls[1],
        ("bugtracker".into(), "https://example.org/issues".into())
    );
    assert_eq!(component.releases.len(), 2);
    assert_eq!(
        component.releases[0].description.as_deref(),
        Some("<p>Faster &lt;search&gt;.</p><ul><li>One</li></ul>")
    );
    assert_eq!(component.releases[1].description, None);
    assert_eq!(component.releases[1].date.as_deref(), Some("2026-11-01"));
}

#[test]
fn takes_the_best_translation_of_each_element() {
    let component = parse(METAINFO, &langs(&["de_DE", "de"])).unwrap();
    assert_eq!(component.name.as_deref(), Some("Notizen"));
    assert_eq!(component.summary.as_deref(), Some("Dinge aufschreiben"));
    assert_eq!(
        component.releases[0].description.as_deref(),
        Some("<p>Schnellere Suche.</p>")
    );
    let french = parse(METAINFO, &langs(&["fr"])).unwrap();
    assert_eq!(
        french.name.as_deref(),
        Some("Notes"),
        "untranslated when none matches"
    );
}

#[test]
fn refuses_what_is_not_a_component() {
    assert!(parse("<svg/>", &[]).is_err());
    assert!(parse("<component>", &[]).is_err());
}

#[test]
fn widens_a_locale_as_gettext_does() {
    assert_eq!(
        variants("de_DE.UTF-8@euro"),
        ["de_DE@euro", "de_DE", "de@euro", "de"]
    );
    assert_eq!(variants("sr"), ["sr"]);
    assert!(variants("C.UTF-8").is_empty());
}
