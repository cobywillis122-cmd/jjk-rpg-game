--!strict
--[[
    DomainExpansion.client — loads the Domain VFX framework module.
    The heavy lifting (overlay/field/lighting shift) lives in the sibling
    ModuleScript `DomainExpansion.luau`, which also runs the optional auto-demo.
    Gameplay scripter can require that module directly to drive real domain turns:
        local Domain = require(...VFX.DomainExpansion)
        Domain:Play(domainColor)
]]

require(script.Parent.DomainExpansion)
return nil
