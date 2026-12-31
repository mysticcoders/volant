/** The tutorial extension's source, built and tested in volant-extensions before it was copied here. */
export const extensionSource = String.raw`use serde::Deserialize;
use volant_extension_kit::{serde, serde_json, volant_extension, Item, Reply, Request};

const PAGE: &str = "https://lobste.rs/hottest.json";

#[derive(Deserialize)]
#[serde(crate = "volant_extension_kit::serde")]
struct Story {
    title: String,
    url: Option<String>,
    comments_url: String,
    score: i64,
}

/// Asks for the page, then turns its stories into rows that match the typed text.
fn respond(request: &Request) -> Result<Reply, String> {
    if request.is_plan() {
        return Ok(Reply::fetch(vec![PAGE.to_string()]));
    }
    let page = request.responses.first().filter(|page| page.ok())
        .ok_or("Lobsters didn't answer. Try again.")?;
    let stories: Vec<Story> = serde_json::from_str(&page.body)
        .map_err(|_| "Lobsters sent something unexpected.")?;
    let typed = request.query.trim().to_lowercase();
    let matching = stories.into_iter()
        .filter(|story| story.title.to_lowercase().contains(&typed));
    let rows = matching.map(|story| Item {
        title: story.title,
        subtitle: Some(format!("{} points", story.score)),
        url: story.url.or_else(|| Some(story.comments_url.clone())),
        secondary_url: Some(story.comments_url),
        secondary_title: Some("Open Comments".into()),
        ..Default::default()
    });
    Ok(Reply::items(rows.collect()))
}

volant_extension!(respond);`;

/** Its tests, which go below the source in the same file. */
export const extensionTests = String.raw`#[cfg(test)]
mod tests {
    use super::*;
    use volant_extension_kit::serde_json::json;
    use volant_extension_kit::testing::{check_manifest, items};

    #[test]
    fn shows_matching_stories() {
        let body = r#"[
            {"title":"Fictional story","url":"https://example.org/a",
             "comments_url":"https://lobste.rs/s/abc","score":12},
            {"title":"Text post","url":null,
             "comments_url":"https://lobste.rs/s/def","score":3}]"#;
        let request = json!({"phase":"render","query":"post",
            "responses":[{"url":PAGE,"status":200,"body":body}]});
        let rows = items(respond, request);
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0]["url"], "https://lobste.rs/s/def");
    }

    #[test]
    fn plans_only_declared_hosts() {
        let manifest = include_str!("../manifest.json");
        check_manifest(manifest, include_str!("lib.rs"), &[PAGE.into()]);
    }
}`;
