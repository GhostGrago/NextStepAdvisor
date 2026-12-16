local _,ns=...
local A={name="Pawn",testedVersion="2.14.3"}; ns.AdapterPawn=A
function A:IsReady() return type(PawnGetItemValue)=="function" or type(Pawn)=="table" end
ns.Compat.Adapter(A,"Pawn",{})
