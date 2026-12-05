package com.smartaid.platform.common;

public record SandboxAdapterStatus(
        String adapterKey,
        String adapterName,
        String mode,
        boolean simulated,
        String badge,
        String disclaimer
) { }
