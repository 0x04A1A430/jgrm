load("@rules_cc//cc:objc_library.bzl", "objc_library")

# Links the system frameworks the folder lock uses from Swift: CryptoKit (the code's salted SHA256) and
# LocalAuthentication (Face ID). An objc_library rather than swift_library, whose rule has no `sdk_frameworks`.
objc_library(
    name = "JerkgramFrameworks",
    srcs = ["JerkgramFrameworks.m"],
    sdk_frameworks = [
        "CryptoKit",
        "LocalAuthentication",
    ],
    visibility = [
        "//visibility:public",
    ],
)
