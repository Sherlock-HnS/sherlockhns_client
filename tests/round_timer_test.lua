local width,height,left=1920,1080,290.59
local graceEnd=0
local calls,fonts,hooks={},{},{}
TEAM_HIDERS,TEAM_KILLERS=1,2
ROUND_WAITING,ROUND_PREP,ROUND_ACTIVE,ROUND_END,ROUND_LMS,ROUND_ROULETTE=1,2,3,4,5,6
TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER,TEXT_ALIGN_RIGHT,TEXT_ALIGN_TOP=0,1,2,3
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function ColorAlpha(c,a) return Color(c.r,c.g,c.b,a) end
color_white=Color(255,255,255)
function math.Round(x) return math.floor(x+.5) end
function math.Clamp(x,a,b) return math.max(a,math.min(b,x)) end
function ScrW() return width end
function ScrH() return height end
function CurTime() return 0 end
local state=ROUND_ACTIVE
function GetGlobalInt(k,d) if k=='sherlockhns_state' then return state end return d end
function GetGlobalFloat(k,d) if k=='sherlockhns_state_end' then return left end if k=='sherlockhns_grace_end' then return graceEnd end return d end
function GetGlobalEntity() end
local killers={}
team={GetPlayers=function(t) return t==TEAM_KILLERS and killers or {} end}
function IsValid(e) return e~=nil and e.valid==true end
function Material() return {IsError=function() return true end} end
function LocalPlayer() return {Team=function() return TEAM_HIDERS end} end
system={IsLinux=function() return false end}
hook={Add=function(event,id,fn) hooks[id]=fn end}
local activeFont
surface={SetFont=function(f) activeFont=f end,GetTextSize=function(t) return #t*fonts[activeFont].size*.59,fonts[activeFont].size end,
 SetDrawColor=function() end,DrawRect=function() end,DrawOutlinedRect=function() end}
draw={RoundedBox=function() end,SimpleText=function(t,f,x,y,c) calls[#calls+1]={text=t,font=f,x=x,y=y,color=c} end}
local UI={Colors={accent=Color(210,168,40),danger=Color(226,76,68),lms=Color(255,204,72),text=Color(236,236,240),muted=Color(160,160,170),subtle=Color(112,112,122)},
 DrawHUDBox=function() end,DrawProgress=function() end,Unit=function(v) return math.max(1,math.Round(v*math.min(width/1920,height/1080))) end,
 GameplayVisible=function() return true end,HUDY=function() return 20 end,Fit=function(t) return t end,
 Font=function() return 'default' end,DisplayFamily=function() return 'VCR OSD Mono' end,FontPixels=function(size,weight,family)
  local id=family..size; fonts[id]={size=size,family=family};return id
 end}
SherlockHNS={UI=UI}
dofile('addon/lua/sherlockhns_client/cl_round.lua')
local paint=hooks.SherlockHnS_RoundHUD
paint()
assert(calls[1].text=='EM ANDAMENTO' and fonts[calls[1].font].family=='VCR OSD Mono')
assert(calls[2].text=='04:50' and calls[3].text=='.59')
assert(fonts[calls[2].font].size==48 and fonts[calls[3].font].size==22)
assert(calls[3].y>calls[2].y and calls[3].x>calls[2].x)
for _,case in ipairs({{60,'01:00','.00'},{59.99,'00:59','.99'},{0,'00:00','.00'},{-1,'00:00','.00'}}) do
 left=case[1]; calls={}; if left<=0 then left=0.00001 end;paint()
 assert(calls[2].text==case[2] and calls[3].text==case[3])
end
state=ROUND_PREP;left=20;calls={};paint()
assert(calls[1].text=='PREPARAÇÃO' and fonts[calls[1].font].family=='VCR OSD Mono')
-- fonte monoespaçada é larga: o rótulo mais longo desce para a fonte menor, os curtos ficam no tamanho normal
state=ROUND_WAITING;left=0;graceEnd=30;calls={};paint()
assert(calls[1].text=='AGUARDANDO TODOS CARREGAREM' and fonts[calls[1].font].size==15,'rótulo longo deve usar a fonte menor')
graceEnd=0;calls={};paint()
assert(calls[1].text=='AGUARDANDO JOGADORES' and fonts[calls[1].font].size==19,'rótulo curto fica no tamanho normal')
state=ROUND_PREP;left=20
width,height=1280,720;hooks.SherlockHnS_TimerFont();calls={};paint()
assert(fonts[calls[2].font].size==32 and fonts[calls[3].font].size==15)
-- killer card to the right of the timer: nick + pill name
local ent={valid=true,formTable={printName='Mr. Frog'},GetPillForm=function() return 'mr_frog' end}
local killer={Nick=function() return 'Fulano' end,Alive=function() return true end}
pk_pills={getMappedEnt=function(p) if p==killer then return ent end end}
killers={killer};state=ROUND_ACTIVE;left=100;calls={};paint()
local seen={}
for _,c in ipairs(calls) do seen[c.text]=c end
assert(seen.KILLER and seen.Fulano and seen['Mr. Frog'],'killer card missing')
assert(seen.Fulano.x>seen['01:40'].x,'killer card should sit right of the timer')
pk_pills=nil;calls={};paint();seen={}
for _,c in ipairs(calls) do seen[c.text]=c end
assert(seen['Sem pill'],'fallback label missing')
state=ROUND_END;calls={};paint();seen={}
for _,c in ipairs(calls) do seen[c.text]=c end
assert(not seen.KILLER,'card hidden outside the round')
print('PASS: killer card, enlarged VCR OSD Mono timer, two-digit hundredths, rollovers, preparation and resize')
