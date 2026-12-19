-- A hand-written fixture in the shape of a widget (script object) doc. Not Blizzard's text.
local SimpleTestBarAPI = {
    Name = "SimpleTestBarAPI",
    Type = "ScriptObject",
    Environment = "All",

    Functions = {
        {
            Name = "SetValue",
            Type = "Function",
            SecretArguments = "AllowedWhenTainted",
            SecretArgumentsAddAspect = { Enum.TestAspect.Value },

            Arguments = {
                { Name = "value", Type = "number", Nilable = false },
            },
        },
        {
            Name = "GetValue",
            Type = "Function",
            SecretReturnsForAspect = { Enum.TestAspect.Value },
            IsProtectedFunction = true,

            Returns = {
                { Name = "value", Type = "number", Nilable = false },
            },
        },
    },

    Events = {},

    Tables = {
        {
            Name = "TestAspect",
            Type = "Enumeration",
            NumValues = 1,
            MinValue = 8,
            MaxValue = 8,
            Fields = {
                { Name = "Value", Type = "TestAspect", EnumValue = 8 },
            },
        },
    },
}

APIDocumentation:AddDocumentationTable(SimpleTestBarAPI)
