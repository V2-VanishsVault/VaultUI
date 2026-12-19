-- A hand-written fixture in the shape of Blizzard's generated API docs. Not Blizzard's text.
local TestUnit = {
    Name = "TestUnit",
    Type = "System",
    Namespace = "C_TestUnit",
    Environment = "All",

    Functions = {
        {
            Name = "GetHealth",
            Type = "Function",
            SecretReturns = true,
            SecretArguments = "AllowedWhenUntainted",
            Documentation = { "Fixture: a getter whose returns are always secret." },

            Arguments = {
                { Name = "unit", Type = "UnitToken", Nilable = false },
                { Name = "usePredicted", Type = "bool", Nilable = false, Default = true },
            },

            Returns = {
                { Name = "health", Type = "number", Nilable = false },
            },
        },
        {
            Name = "IsTestLocked",
            Type = "Function",
            Namespace = "",
            HasRestrictions = true,
            MayReturnNothing = true,

            Returns = {
                { Name = "locked", Type = "bool", Nilable = false, NeverSecret = true },
            },
        },
        {
            Name = "GetMode",
            Type = "Function",
            FutureFlag = "kept verbatim",

            Arguments = {
                { Name = "mode", Type = "TestMode", Nilable = true, Default = Enum.TestMode.Fast },
            },
        },
    },

    Events = {
        {
            Name = "TestUnitChanged",
            Type = "Event",
            LiteralName = "TEST_UNIT_CHANGED",
            SecretWhenTestRestricted = true,
            SynchronousEvent = true,
            Payload = {
                { Name = "unitTarget", Type = "UnitToken", Nilable = false },
            },
        },
    },

    Tables = {
        {
            Name = "TestMode",
            Type = "Enumeration",
            NumValues = 2,
            MinValue = 0,
            MaxValue = 1,
            Fields = {
                { Name = "Slow", Type = "TestMode", EnumValue = 0 },
                { Name = "Fast", Type = "TestMode", EnumValue = 1 },
            },
        },
        {
            Name = "TestInfo",
            Type = "Structure",
            Fields = {
                { Name = "name", Type = "cstring", Nilable = false },
                { Name = "scores", Type = "table", InnerType = "number", Nilable = true },
            },
        },
        {
            Name = "TestConstants",
            Type = "Constants",
            Values = {
                { Name = "MAX_TESTS", Type = "number", Value = 4 },
                { Name = "TWICE_MAX", Type = "number", Value = Constants.TestConstants.MAX_TESTS * 2 },
                { Name = "FROM_GAME", Type = "number", Value = NUM_TEST_SLOTS },
            },
        },
    },

    Predicates = {
        {
            Name = "SecretWhenTestRestricted",
            Type = "Secret",
            Documentation = { "Fixture: values are secret while the test restriction is on." },
        },
        {
            Name = "HasRestrictions",
            Type = "Precondition",
            FailureMode = "ReturnNothing",
        },
    },
}

APIDocumentation:AddDocumentationTable(TestUnit)
