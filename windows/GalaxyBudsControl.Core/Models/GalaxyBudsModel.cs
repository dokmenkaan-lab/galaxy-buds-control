namespace GalaxyBudsControl.Core.Models;

/// <summary>Physical industrial design form factor for procedural vector artwork.</summary>
public enum BudsFormFactor
{
    Pebble,
    BladeStem
}

/// <summary>All 10 supported Samsung Galaxy Buds 2, 3, 4, FE, Core, and Pro series models.</summary>
public enum GalaxyBudsModel
{
    BudsPro,
    Buds2,
    Buds2Pro,
    BudsFE,
    BudsCore,
    Buds3,
    Buds3Pro,
    Buds3FE,
    Buds4,
    Buds4Pro
}

public sealed record BudsModelCapabilities(
    bool SupportsAdaptiveMode,
    bool SupportsAncStrength,
    int AncStrengthSteps,
    int MaxAmbientStep,
    bool SupportsExtraHighAmbient,
    bool SupportsVoiceDetect,
    bool SupportsSirenDetect,
    bool SupportsAdaptiveVolume,
    bool SupportsCustomEqualizer,
    bool SupportsBladeLights,
    bool SupportsSwipeVolume,
    bool SupportsEdgeDoubleTapVolume,
    bool SupportsPauseMediaWhenRemoved,
    bool UsesPinchGestures,
    bool UsesThreeByteOneEarbudAnc,
    bool UsesBitmaskNoiseCycle,
    bool UsesSingleByteTouchLock)
{
    public IReadOnlyList<ListeningMode> SupportedListeningModes =>
        SupportsAdaptiveMode
            ? [ListeningMode.Off, ListeningMode.Anc, ListeningMode.Ambient, ListeningMode.Adaptive]
            : [ListeningMode.Off, ListeningMode.Anc, ListeningMode.Ambient];

    public IReadOnlyList<EqualizerPreset> SupportedEqualizerPresets =>
        SupportsCustomEqualizer
            ? Enum.GetValues<EqualizerPreset>()
            : Enum.GetValues<EqualizerPreset>().Where(p => p != EqualizerPreset.Custom).ToArray();
}

public static class GalaxyBudsModelCatalog
{
    public static readonly GalaxyBudsModel[] AllModels = Enum.GetValues<GalaxyBudsModel>();

    public static string GetModelNumber(this GalaxyBudsModel model) => model switch
    {
        GalaxyBudsModel.BudsPro => "SM-R190",
        GalaxyBudsModel.Buds2 => "SM-R177",
        GalaxyBudsModel.Buds2Pro => "SM-R510",
        GalaxyBudsModel.BudsFE => "SM-R400N",
        GalaxyBudsModel.BudsCore => "SM-R410",
        GalaxyBudsModel.Buds3 => "SM-R530",
        GalaxyBudsModel.Buds3Pro => "SM-R630",
        GalaxyBudsModel.Buds3FE => "SM-R420",
        GalaxyBudsModel.Buds4 => "SM-R540",
        GalaxyBudsModel.Buds4Pro => "SM-R640",
        _ => "SM-R510"
    };

    public static string GetDisplayName(this GalaxyBudsModel model) => model switch
    {
        GalaxyBudsModel.BudsPro => "Galaxy Buds Pro",
        GalaxyBudsModel.Buds2 => "Galaxy Buds2",
        GalaxyBudsModel.Buds2Pro => "Galaxy Buds2 Pro",
        GalaxyBudsModel.BudsFE => "Galaxy Buds FE",
        GalaxyBudsModel.BudsCore => "Galaxy Buds Core",
        GalaxyBudsModel.Buds3 => "Galaxy Buds3",
        GalaxyBudsModel.Buds3Pro => "Galaxy Buds3 Pro",
        GalaxyBudsModel.Buds3FE => "Galaxy Buds3 FE",
        GalaxyBudsModel.Buds4 => "Galaxy Buds4",
        GalaxyBudsModel.Buds4Pro => "Galaxy Buds4 Pro",
        _ => "Galaxy Buds2 Pro"
    };

    public static BudsFormFactor GetFormFactor(this GalaxyBudsModel model) => model switch
    {
        GalaxyBudsModel.BudsPro or GalaxyBudsModel.Buds2 or GalaxyBudsModel.Buds2Pro
            or GalaxyBudsModel.BudsFE or GalaxyBudsModel.BudsCore => BudsFormFactor.Pebble,
        _ => BudsFormFactor.BladeStem
    };

    public static BudsModelCapabilities GetCapabilities(this GalaxyBudsModel model) => model switch
    {
        GalaxyBudsModel.BudsPro => new(false, true, 2, 3, false, true, false, false, false, false, false, true, false, false, false, false, true),
        GalaxyBudsModel.Buds2 => new(false, false, 0, 2, false, false, false, false, false, false, false, true, false, false, false, false, false),
        GalaxyBudsModel.Buds2Pro => new(false, false, 0, 2, true, true, false, false, false, false, false, true, false, false, false, false, false),
        GalaxyBudsModel.BudsFE or GalaxyBudsModel.BudsCore => new(false, false, 0, 2, false, false, false, false, false, false, false, false, false, false, false, false, false),
        GalaxyBudsModel.Buds3 => new(false, true, 5, 2, false, false, false, false, true, false, true, false, true, true, true, true, false),
        GalaxyBudsModel.Buds3Pro => new(true, true, 5, 4, false, true, true, true, true, true, true, false, true, true, true, true, false),
        GalaxyBudsModel.Buds3FE => new(false, true, 5, 3, false, false, false, false, true, false, true, false, true, true, true, true, false),
        GalaxyBudsModel.Buds4 => new(false, true, 5, 3, false, true, false, true, true, false, true, false, true, true, true, true, false),
        GalaxyBudsModel.Buds4Pro => new(true, true, 5, 4, true, true, true, true, true, false, true, false, true, true, true, true, false),
        _ => new(false, false, 0, 2, true, true, false, false, false, false, false, true, false, false, false, false, false)
    };

    public static (GalaxyBudsModel Model, string ColorName)? IdentifyByModelColorId(ushort id) => id switch
    {
        // Buds Pro (SM-R190)
        298 => (GalaxyBudsModel.BudsPro, "Phantom Black"),
        299 => (GalaxyBudsModel.BudsPro, "Phantom Silver"),
        300 => (GalaxyBudsModel.BudsPro, "Phantom Violet"),
        301 => (GalaxyBudsModel.BudsPro, "Phantom White"),
        // Buds2 (SM-R177)
        313 => (GalaxyBudsModel.Buds2, "White"),
        314 => (GalaxyBudsModel.Buds2, "Graphite"),
        315 => (GalaxyBudsModel.Buds2, "Yellow"),
        316 => (GalaxyBudsModel.Buds2, "Olive"),
        317 => (GalaxyBudsModel.Buds2, "Lavender"),
        318 => (GalaxyBudsModel.Buds2, "Thom Browne"),
        319 => (GalaxyBudsModel.Buds2, "Maison Kitsuné"),
        320 => (GalaxyBudsModel.Buds2, "Onyx"),
        321 => (GalaxyBudsModel.Buds2, "Grey"),
        14337 => (GalaxyBudsModel.Buds2, "Standard"),
        // Buds Core (SM-R410)
        322 => (GalaxyBudsModel.BudsCore, "Graphite"),
        323 => (GalaxyBudsModel.BudsCore, "White"),
        // Buds2 Pro (SM-R510)
        325 => (GalaxyBudsModel.Buds2Pro, "Standard"),
        326 => (GalaxyBudsModel.Buds2Pro, "Graphite"),
        327 => (GalaxyBudsModel.Buds2Pro, "White"),
        328 => (GalaxyBudsModel.Buds2Pro, "Bora Purple"),
        // Buds FE (SM-R400N)
        330 => (GalaxyBudsModel.BudsFE, "Graphite"),
        331 => (GalaxyBudsModel.BudsFE, "White"),
        // Buds3 (SM-R530)
        333 => (GalaxyBudsModel.Buds3, "Silver"),
        334 => (GalaxyBudsModel.Buds3, "White"),
        // Buds3 Pro (SM-R630)
        340 => (GalaxyBudsModel.Buds3Pro, "Silver"),
        341 => (GalaxyBudsModel.Buds3Pro, "White"),
        // Buds3 FE (SM-R420)
        347 => (GalaxyBudsModel.Buds3FE, "Silver"),
        348 => (GalaxyBudsModel.Buds3FE, "White"),
        // Buds4 (SM-R540)
        355 => (GalaxyBudsModel.Buds4, "Black"),
        356 => (GalaxyBudsModel.Buds4, "White"),
        // Buds4 Pro (SM-R640)
        359 => (GalaxyBudsModel.Buds4Pro, "Black"),
        360 => (GalaxyBudsModel.Buds4Pro, "White"),
        361 => (GalaxyBudsModel.Buds4Pro, "Apricot"),
        _ => null
    };

    public static GalaxyBudsModel? IdentifyByModelNumber(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        var upper = text.Trim().ToUpperInvariant();
        if (upper.Contains("R640")) return GalaxyBudsModel.Buds4Pro;
        if (upper.Contains("R540")) return GalaxyBudsModel.Buds4;
        if (upper.Contains("R630")) return GalaxyBudsModel.Buds3Pro;
        if (upper.Contains("R420")) return GalaxyBudsModel.Buds3FE;
        if (upper.Contains("R530")) return GalaxyBudsModel.Buds3;
        if (upper.Contains("R510")) return GalaxyBudsModel.Buds2Pro;
        if (upper.Contains("R177")) return GalaxyBudsModel.Buds2;
        if (upper.Contains("R400")) return GalaxyBudsModel.BudsFE;
        if (upper.Contains("R410")) return GalaxyBudsModel.BudsCore;
        if (upper.Contains("R190")) return GalaxyBudsModel.BudsPro;
        return null;
    }

    public static GalaxyBudsModel? IdentifyByName(string? name)
    {
        if (string.IsNullOrWhiteSpace(name)) return null;
        var lower = name.Trim().ToLowerInvariant();
        if (lower.Contains("buds4 pro") || lower.Contains("buds 4 pro") || lower.Contains("sm-r640")) return GalaxyBudsModel.Buds4Pro;
        if (lower.Contains("buds4") || lower.Contains("buds 4") || lower.Contains("sm-r540")) return GalaxyBudsModel.Buds4;
        if (lower.Contains("buds3 pro") || lower.Contains("buds 3 pro") || lower.Contains("sm-r630")) return GalaxyBudsModel.Buds3Pro;
        if (lower.Contains("buds3 fe") || lower.Contains("buds 3 fe") || lower.Contains("sm-r420")) return GalaxyBudsModel.Buds3FE;
        if (lower.Contains("buds3") || lower.Contains("buds 3") || lower.Contains("sm-r530")) return GalaxyBudsModel.Buds3;
        if (lower.Contains("buds2 pro") || lower.Contains("buds 2 pro") || lower.Contains("sm-r510")) return GalaxyBudsModel.Buds2Pro;
        if (lower.Contains("buds2") || lower.Contains("buds 2") || lower.Contains("sm-r177")) return GalaxyBudsModel.Buds2;
        if (lower.Contains("buds fe") || lower.Contains("sm-r400")) return GalaxyBudsModel.BudsFE;
        if (lower.Contains("buds core") || lower.Contains("sm-r410")) return GalaxyBudsModel.BudsCore;
        if (lower.Contains("buds pro") || lower.Contains("sm-r190")) return GalaxyBudsModel.BudsPro;
        return null;
    }

    public static bool LooksLikeBuds(string? name)
    {
        if (string.IsNullOrWhiteSpace(name)) return false;
        if (IdentifyByName(name) is not null) return true;
        var lower = name.ToLowerInvariant();
        return lower.Contains("galaxy buds") || lower.Contains("buds") || lower.Contains("sm-r");
    }
}
