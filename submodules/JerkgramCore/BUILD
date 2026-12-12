load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "jgrmCore",
    module_name = "jgrmCore",
    srcs = glob(["Sources/**/*.swift"]),
    copts = ["-warnings-as-errors"],
    visibility = ["//visibility:public"],
)
