-- Server-only. See docs/season-pass.md before enabling Marketplace prompts.
return {
    -- One distinct Roblox Game Pass per UTC calendar month. Never reuse IDs.
    PassIds = {
        -- ["2027-01"] = 123456789,
    },
    -- Single free Limited avatar accessory. Zero disables the claim prompt.
    SahurAssetId = 0,
    -- Must match the live universe that owns the offers. Studio never opens purchases.
    UniverseId = 0,
}
