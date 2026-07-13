#version 2

#include "script/include/player.lua"

MAX_DIST = 9999
DONE_TIMER = 2.0
BURN_TIME = 500
PLAYER_HIT_RADIUS = 0.1

buttonShape = 0
emitterShape = 0
emitterLocation = 0
emitterOffset = nil
vaultDoors = {}
deflectors = {}
laserLoop = 0
laserHitLoop = 0
laserHitSound = 0
laserSprite = 0
laserDist = 0
laserHitScale = 0
disableTimer = 0
frame = nil

function rnd(mi, ma)
	return math.random(1000)/1000*(ma-mi) + mi
end

function rndVec(t)
	return Vec(rnd(-t, t), rnd(-t, t), rnd(-t, t))
end 

function server.init()
	frame = 0
	cachedRays = {}
	
	buttonShape = FindShape("button")
	emitterShape = FindShape("emitter")
	emitterLocation = FindLocation("emitter")
	
	emitterOffset = TransformToLocalTransform(GetShapeWorldTransform(emitterShape), GetLocationTransform(emitterLocation))
	
	vaultDoors = FindBodies("vaultdoor", true)
	laserHitSound = LoadSound("light/spark0.ogg")

	enabled = false
	
	if buttonShape ~= 0 then
		SetTag(buttonShape, "interact", "loc@TURN_ON")
	end
end

function setEnabled(e)
	enabled = e
	if buttonShape ~= 0 then
		if enabled then
			SetTag(buttonShape, "interact", "loc@TURN_OFF")
		else
			SetTag(buttonShape, "interact", "loc@TURN_ON")
		end
	end

	for p in Players() do
		ClientCall(p, "client.setEnabled", e)
	end
end

function emitSmoke(pos)
	ParticleReset()
	ParticleType("smoke")
	ParticleColor(0.8, 0.8, 0.8)
	ParticleRadius(0.2, 0.4)
	ParticleAlpha(0.5, 0)
	ParticleDrag(0.5)
	ParticleGravity(rnd(0.0, 2.0))
	SpawnParticle(VecAdd(pos, rndVec(0.01)), rndVec(0.1), rnd(1.0, 3.0))

	ParticleReset()
	ParticleEmissive(5, 0, "easeout")
	ParticleGravity(-10)
	ParticleRadius(0.01, 0.0, "easein")
	ParticleColor(0.2, 1, 0.2)
	ParticleTile(4)
	local vel = VecAdd(Vec(0, 1, 0), rndVec(2.0))
	SpawnParticle(pos, vel, rnd(1.0, 2.0))
end

function getDistanceToLineSegment(point, p0, p1)
    local line_vec = VecSub(p1, p0)
    local pnt_vec = VecSub(point, p0)
    local line_len = VecLength(line_vec)
    local line_unitvec = VecNormalize(line_vec)
    local pnt_vec_scaled = VecScale(pnt_vec, 1.0/line_len)
    local t = VecDot(line_unitvec, pnt_vec_scaled)    
    if t < 0.0 then
        t = 0.0
    elseif t > 1.0 then
        t = 1.0
	end
    local nearest = VecScale(line_vec, t)
    local dist = VecLength(VecSub(nearest, pnt_vec))
    nearest = VecAdd(nearest, p0)
    return dist, nearest
end

function shootLaser(body, shape, origin, dir, currentLength, deflectorsHit, isserver, rays1, dt)
	--Raycast
	QueryRequire("physical")
	if shape ~= 0 then
		QueryRejectShape(shape)
	end
	if body ~= 0 then
		QueryRejectBody(body)
	end

	if emitterShape ~= 0 then
		QueryRejectShape(emitterShape)
		local eBody = GetShapeBody(emitterShape)
		if eBody ~= 0 then
			QueryRejectBody(eBody)
		end
	end

	local hit, hitDist, hitShape, hitPlayer, hitFactor, hitNormal = QueryShot(origin, dir, MAX_DIST, 0)

	local length = MAX_DIST
	if hit then
		length = hitDist
	end
	local hitPoint = VecAdd(origin, VecScale(dir, length))
	
	if isserver then
		ray = {}
		ray.o = origin
		ray.h = hitPoint
		rays1[#rays1+1] = ray
	end

	if isserver then
		if hit and hitPlayer ~= 0 then
			SetPlayerVelocity(VecScale(hitNormal, -5), hitPlayer)
			if IsMultiplayer() then
				ApplyPlayerDamage(hitPlayer, 2.0 * dt * hitFactor, "Laser")
			end
			PlaySound(laserHitSound, hitPoint)
		end
	end
	
	local hitBody = GetShapeBody(hitShape)
	if HasTag(hitBody, "mirror2") and currentLength < MAX_DIST then
		local alreadyHit = false
		for i=1, #deflectorsHit do
			if deflectorsHit[i] == hitBody then
				alreadyHit = true
				break
			end
		end
		if not alreadyHit then
			deflectorsHit[#deflectorsHit+1] = hitBody
			local ht = GetBodyTransform(hitBody)
			local refDir = TransformToParentVec(ht, Vec(0, 0, 1))

            if not isserver then
                SetShapeEmissiveScale(hitShape, 1)
            end
			return shootLaser(hitBody, hitShape, ht.pos, refDir, currentLength + length, deflectorsHit, isserver, rays1, dt)
		end
	end

	if HasTag(hitBody, "mirror") and currentLength < MAX_DIST then
		local refDir = VecSub(dir, VecScale(hitNormal, VecDot(hitNormal, dir)*2))
		return shootLaser(hitBody, hitShape, hitPoint, refDir, currentLength + length, deflectorsHit, isserver, rays1, dt)
	end

	return currentLength + length, hitPoint, hitBody, hitShape
end

function checkRayListsEqual(rays1, rays2)
	if #rays1 ~= #rays2 then
		return false
	end

	for i=1,#rays1 do
		local o1 = rays1[i].o
		local o2 = rays2[i].o
		local h1 = rays1[i].h
		local h2 = rays2[i].h

		local diffOrigin = VecLength(VecSub(o1,o2))
		local diffHitpoint = VecLength(VecSub(h1,h2))

		if diffOrigin > 0.01 then
			return false
		end

		if diffHitpoint > 0.01 then
			return false
		end
	end

	return true
end

function server.tick(dt)
	-- per instance laser activation
	local myVehicle = 0
	if emitterShape ~= 0 then
		myVehicle = GetBodyVehicle(GetShapeBody(emitterShape))
	end
	
	if myVehicle ~= 0 then
		enabled = HasTag(myVehicle, "cram_firing")
	else
		enabled = false
	end

	if enabled then
		local emitTransform = TransformToParentTransform(GetShapeWorldTransform(emitterShape), emitterOffset)
		local origin = emitTransform.pos
		local dir = TransformToParentVec(emitTransform, Vec(0, 0, -1))
		
		local rays1 = {}
		local emitterBody = 0
		if emitterShape ~= 0 then
			emitterBody = GetShapeBody(emitterShape)
		end
		
		local _, hitPoint, hitBody, _hitShape = shootLaser(emitterBody, emitterShape, origin, dir, 0, {}, true, rays1, dt)

		if not checkRayListsEqual(rays1, cachedRays) then
			for i in Players() do
				ClientCall(i, "client.setRays", rays1)
			end

			cachedRays = {}
			for i=1,#rays1 do
				ray = {}
				ray.o = rays1[i].o
				ray.h = rays1[i].h
				cachedRays[#cachedRays+1] = ray
			end
		end

		for i = 1, #vaultDoors do
			if hitBody == vaultDoors[i] then
				RemoveTag(vaultDoors[i], "unbreakable")
			end
		end

		MakeHole(hitPoint, 0.02, 0.02, 0, true)
	end

	SetBool("level.laser", enabled)

	if GetBool("level.vaultbroken") then
		disableTimer = disableTimer + dt
		if disableTimer > 3 then
			setEnabled(false)
			SetBool("level.vaultbroken", false)
		end
	end
end

rays = {}

function client.setRays(r)
	rays = r
end

function drawLasers()
	for i=1,#rays do
		local o = rays[i].o
		local h = rays[i].h

		local t = Transform(VecLerp(o, h, 0.5))
		local xAxis = VecNormalize(VecSub(h, o))
		local zAxis = VecNormalize(VecSub(o, GetCameraTransform().pos))
		t.rot = QuatAlignXZ(xAxis, zAxis)
		local length = VecLength(VecSub(o, h))
		DrawSprite(laserSprite, t, length, 0.05+math.random()*0.01, 4, 8, 4, 1, true, true)
		DrawSprite(laserSprite, t, length, 0.5, 0.2, 1.0, 0.2, 1, true, true)
	end
end

function client.init()
	enabled = false
	
	emitterShape = FindShape("emitter")
	emitterLocation = FindLocation("emitter")
	
	emitterOffset = TransformToLocalTransform(GetShapeWorldTransform(emitterShape), GetLocationTransform(emitterLocation))
	
	laserLoop = LoadLoop("laser-loop.ogg")
	laserHitLoop = LoadLoop("laser-hit-loop.ogg")
	laserSprite = LoadSprite("gfx/laser.png")
	deflectors = FindBodies("mirror2", true)
end

function client.setEnabled(e)
	enabled = e
	rays = {}
end

function client.render(dt)
	-- per instance laser activation
	local myVehicle = 0
	if emitterShape ~= 0 then
		myVehicle = GetBodyVehicle(GetShapeBody(emitterShape))
	end
	
	if myVehicle ~= 0 then
		enabled = HasTag(myVehicle, "cram_firing")
	else
		enabled = false
	end

	if not enabled then
		rays = {}
	end

	drawLasers()

	for i=1, #deflectors do
		local shapes = GetBodyShapes(deflectors[i])
		if #shapes > 0 then
			SetShapeEmissiveScale(shapes[1], 0)
		end
	end

	if enabled then
		local emitTransform = TransformToParentTransform(GetShapeWorldTransform(emitterShape), emitterOffset)
		local origin = emitTransform.pos
		local dir = TransformToParentVec(emitTransform, Vec(0, 0, -1))
		
		PlayLoop(laserLoop, origin, 0.5)
		local emitterBody = 0
		if emitterShape ~= 0 then
			emitterBody = GetShapeBody(emitterShape)
		end
		
		local length, hitPoint, _, _hitShape = shootLaser(emitterBody, emitterShape, origin, dir, 0, {}, false, {}, dt)
		if length ~= laserDist then
			laserHitScale = 1
			laserDist = length
		end
		laserHitScale = math.max(0.0, laserHitScale - dt)
		if laserHitScale > 0 then
			PlayLoop(laserHitLoop, hitPoint, laserHitScale)
			PointLight(hitPoint, 0.2, 1.0, 0.2, rnd(2.0, 4.0)*laserHitScale)
		end
		PointLight(hitPoint, 0.2, 1.0, 0.2, rnd(0.5, 1.0))
		emitSmoke(hitPoint)
		SetShapeEmissiveScale(emitterShape, 1)
	else
		SetShapeEmissiveScale(emitterShape, 0)
	end
end