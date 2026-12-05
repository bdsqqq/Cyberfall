local P=Game.GetPlayer(); local S=P:FindComponentByName(CName.new("slots"))
local function foot(n) local ok,wt=S:GetSlotTransform(CName.new(n)); return QM.q(wt:GetOrientation()), wt:GetWorldPosition():ToVector4() end
local function ang(a,b) local d=math.abs(a.r*b.r+a.i*b.i+a.j*b.j+a.k*b.k); if d>1 then d=1 end; return math.deg(2*math.acos(d)) end
local o0,p0=foot("left_foot")
local th=math.rad(60)
local rz={r=math.cos(th/2), i=0, j=0, k=math.sin(th/2)}
local want=QM.mul(rz,o0)                                  -- the rest orientation turned 60 degrees about world up
local e=IKTargetAddEvent.new(); e.bodyPart=CName.new("ikLeftLeg")
e:SetStaticTarget(Vector4.new(p0.x,p0.y,p0.z,1))
e:SetStaticOrientationTarget(Quaternion.new(want.i,want.j,want.k,want.r))
e.request.weightPosition=1.0; e.request.weightOrientation=1.0; e.request.priority=-100; e.request.transitionIn=0.0
P:QueueEvent(e); CF_EVT=e
return string.format("sent; rest->want angle %.1f deg", ang(o0,want))
