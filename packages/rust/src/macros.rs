//! Authoring macro: nested `key: value` syntax that builds a [`FeatureMap`]
//! the way the TypeScript example builds a map with object literals.
//!
//! Object keys may be bare identifiers (`status: "live"`) or string literals
//! (`"price-by-weight": { ... }`); values are nested `{ ... }` objects,
//! `[ ... ]` arrays, or any expression convertible into `serde_json::Value`.
//! Member order is declaration order, matching `serde_json`'s
//! `preserve_order` feature.

/// Build a [`crate::FeatureMap`] from nested `key: value` syntax:
///
/// ```ignore
/// let map = feature_map! {
///     storefront: "Storefront" {
///         home: {
///             status: "live",
///             entry: "src/home.ts",
///             expect: "today's catch lists the fish in stock"
///         }
///     }
/// };
/// ```
///
/// Each top-level entry is `area_key: "Area name" { segment: { fields } }`.
/// Inside a node, `children: { segment: { fields } }` nests child nodes.
#[macro_export]
macro_rules! feature_map {
    // -- internal: object entries -> ordered (key, value) pairs -----------
    (@obj { $($body:tt)* }) => {
        $crate::feature_map!(@obj_pairs [] $($body)*)
    };
    (@obj_pairs [ $($pairs:tt)* ]) => {{
        let entries: ::std::vec::Vec<(
            ::std::string::String,
            $crate::serde_json::Value,
        )> = ::std::vec![$($pairs)*];
        $crate::serde_json::Value::Object(entries.into_iter().collect())
    }};
    (@obj_pairs [ $($pairs:tt)* ] $key:tt : { $($inner:tt)* } , $($rest:tt)*) => {
        $crate::feature_map!(@obj_pairs [
            $($pairs)*
            (
                ::std::string::String::from($crate::feature_map!(@key $key)),
                $crate::feature_map!(@obj { $($inner)* }),
            ),
        ] $($rest)*)
    };
    (@obj_pairs [ $($pairs:tt)* ] $key:tt : { $($inner:tt)* }) => {
        $crate::feature_map!(@obj_pairs [
            $($pairs)*
            (
                ::std::string::String::from($crate::feature_map!(@key $key)),
                $crate::feature_map!(@obj { $($inner)* }),
            ),
        ])
    };
    (@obj_pairs [ $($pairs:tt)* ] $key:tt : [ $($items:tt)* ] , $($rest:tt)*) => {
        $crate::feature_map!(@obj_pairs [
            $($pairs)*
            (
                ::std::string::String::from($crate::feature_map!(@key $key)),
                $crate::feature_map!(@arr { $($items)* }),
            ),
        ] $($rest)*)
    };
    (@obj_pairs [ $($pairs:tt)* ] $key:tt : [ $($items:tt)* ]) => {
        $crate::feature_map!(@obj_pairs [
            $($pairs)*
            (
                ::std::string::String::from($crate::feature_map!(@key $key)),
                $crate::feature_map!(@arr { $($items)* }),
            ),
        ])
    };
    (@obj_pairs [ $($pairs:tt)* ] $key:tt : $value:expr , $($rest:tt)*) => {
        $crate::feature_map!(@obj_pairs [
            $($pairs)*
            (
                ::std::string::String::from($crate::feature_map!(@key $key)),
                $crate::serde_json::Value::from($value),
            ),
        ] $($rest)*)
    };
    (@obj_pairs [ $($pairs:tt)* ] $key:tt : $value:expr) => {
        $crate::feature_map!(@obj_pairs [
            $($pairs)*
            (
                ::std::string::String::from($crate::feature_map!(@key $key)),
                $crate::serde_json::Value::from($value),
            ),
        ])
    };

    // -- internal: array items -> Value -----------------------------------
    (@arr { $($items:tt)* }) => {
        $crate::feature_map!(@arr_items [] $($items)*)
    };
    (@arr_items [ $($elems:tt)* ]) => {
        $crate::serde_json::Value::Array(::std::vec![$($elems)*])
    };
    (@arr_items [ $($elems:tt)* ] { $($inner:tt)* } , $($rest:tt)*) => {
        $crate::feature_map!(@arr_items [
            $($elems)*
            $crate::feature_map!(@obj { $($inner)* }),
        ] $($rest)*)
    };
    (@arr_items [ $($elems:tt)* ] { $($inner:tt)* }) => {
        $crate::feature_map!(@arr_items [
            $($elems)*
            $crate::feature_map!(@obj { $($inner)* }),
        ])
    };
    (@arr_items [ $($elems:tt)* ] $value:expr , $($rest:tt)*) => {
        $crate::feature_map!(@arr_items [
            $($elems)*
            $crate::serde_json::Value::from($value),
        ] $($rest)*)
    };
    (@arr_items [ $($elems:tt)* ] $value:expr) => {
        $crate::feature_map!(@arr_items [
            $($elems)*
            $crate::serde_json::Value::from($value),
        ])
    };

    // -- internal: object keys are bare identifiers or string literals ----
    (@key $ident:ident) => { ::std::stringify!($ident) };
    (@key $literal:literal) => { $literal };

    // -- public: area entries -> FeatureMap -------------------------------
    ( $( $area_key:tt : $name:literal { $($body:tt)* } ),* $(,)? ) => {
        $crate::define_map(::std::vec![
            $(
                (
                    $crate::feature_map!(@key $area_key),
                    $crate::area(
                        $name,
                        $crate::feature_map!(@obj { $($body)* }),
                    ),
                )
            ),*
        ])
    };
}
