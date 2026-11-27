//! URL validation and audit redaction.
//!
//! Audit records include a URL, but query strings and userinfo are common
//! places for API tokens. Sensitive values are replaced before serialization.

const SENSITIVE_MARKERS: [&str; 11] = [
    "token", "key", "secret", "password", "passwd", "authorization", "auth", "sig", "signature",
    "credential", "session",
];

pub fn validate_url(input: &str) -> Result<(), String> {
    let rest = if let Some(value) = input.strip_prefix("https://") {
        value
    } else if let Some(value) = input.strip_prefix("http://") {
        value
    } else {
        return Err("url must start with http:// or https://".to_string());
    };

    let authority_end = rest
        .find(['/', '?', '#'])
        .unwrap_or(rest.len());
    let authority = &rest[..authority_end];
    if authority.is_empty() {
        return Err("url must include a host".to_string());
    }
    if authority.contains('@') {
        return Err("url must not embed credentials in userinfo".to_string());
    }
    if authority.bytes().any(|byte| byte.is_ascii_whitespace()) {
        return Err("url host must not contain whitespace".to_string());
    }
    Ok(())
}

pub fn redact(input: &str) -> String {
    let (scheme, rest) = if let Some(value) = input.strip_prefix("https://") {
        ("https://", value)
    } else if let Some(value) = input.strip_prefix("http://") {
        ("http://", value)
    } else {
        return "[invalid-url]".to_string();
    };

    let authority_end = rest.find(['/', '?', '#']).unwrap_or(rest.len());
    let authority = &rest[..authority_end];
    let tail = &rest[authority_end..];
    let host = authority.rsplit_once('@').map_or(authority, |(_, host)| host);

    let (before_fragment, fragment) = match tail.split_once('#') {
        Some((left, right)) => (left, Some(right)),
        None => (tail, None),
    };
    let (path, query) = match before_fragment.split_once('?') {
        Some((left, right)) => (left, Some(right)),
        None => (before_fragment, None),
    };

    let mut out = format!("{scheme}{host}{path}");
    if let Some(query) = query {
        let redacted = query
            .split('&')
            .map(|pair| {
                let key = pair.split_once('=').map_or(pair, |(key, _)| key);
                if is_sensitive_key(key) {
                    format!("{key}=redacted")
                } else {
                    pair.to_string()
                }
            })
            .collect::<Vec<_>>()
            .join("&");
        out.push('?');
        out.push_str(&redacted);
    }
    if let Some(fragment) = fragment {
        out.push('#');
        out.push_str(fragment);
    }
    out
}

fn is_sensitive_key(key: &str) -> bool {
    let lowered = key.to_ascii_lowercase();
    SENSITIVE_MARKERS
        .iter()
        .any(|marker| lowered.contains(marker))
}
