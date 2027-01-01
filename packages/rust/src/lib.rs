//! Canonical feature-map builder, Tier1 gates and text views.
//!
//! Mirrors `spec/README.md`: ordered maps/nodes are kept with
//! `serde_json`'s `preserve_order` feature, so member order survives
//! parse -> emit unchanged.
pub mod canonical;
pub mod dsl;
pub mod gates;
mod macros;

#[doc(hidden)]
pub use serde_json;

pub use canonical::{
    from_canonical, parse_canonical, stringify_canonical, to_canonical, Labels, LoadedCanonical,
    CANONICAL_VERSION,
};
pub use dsl::{
    area, dedup_statuses, define_map, derive_statuses, feature, flatten, make_dsl, Area, Dsl,
    FeatureMap, Flat,
};
pub use gates::{check, drift, list_rows, render, summary};

pub const VERSION: &str = env!("CARGO_PKG_VERSION");