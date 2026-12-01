fn main() {
    println!("cargo:rerun-if-changed=proto/hypr_connect.proto");
    prost_build::compile_protos(&["proto/hypr_connect.proto"], &["proto"])
        .expect("hypr_connect.proto konnte nicht uebersetzt werden");
}
