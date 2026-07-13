function rnd(mi,ma)
	return math.random(0,1000)/1000*(ma-mi)+mi
end
function clamp(value, mi, ma)
	if value < mi then value = mi end
	if value > ma then value = ma end
	return value
end

function math.clamp(val, lower, upper)
    if lower > upper then lower, upper = upper, lower end -- swap if boundaries supplied the wrong way
    return math.max(lower, math.min(upper, val))
end


function RSV(r)
	local theta = math.random() * 2 * math.pi
	local phi = math.acos(2 * math.random() - 1)

	local x = r * math.sin(phi) * math.cos(theta)
	local y = r * math.sin(phi) * math.sin(theta)
	local z = r * math.cos(phi)

	return Vec(x, y, z)
end

function randomFloat(min,max)
	min=tonumber(min)or 0
	max=tonumber(max)or 1
	return math.random()*(max-min)+min
end

function init()	
	vehicle = FindVehicle("TABS")
	detectrange = tonumber(GetTagValue(vehicle, "detect"))
	firerange = tonumber(GetTagValue(vehicle, "fire"))	
	
	
	hullbody = FindBody("hull")	
	gunbody = FindBody("gun")
	turretbody = FindBody("turret")	
	
	hullmass = GetBodyMass(hullbody)
	turretmass = GetBodyMass(turretbody)
	
	jointx = FindJoint("turretx")
	jointy = FindJoint("turrety")

	nocollision = FindShapes("nocol")
	nocollision2 = FindShapes("nocol2")	
	barrel = FindLights("barrelpos")

	active = false
	fire = false	
	cooltime = 0
	health = true
	canoncooltime = 0

	randomtime = 0
	
end

function Distance(a, b)
	local sub = VecSub(a, b)
	return sub[1]^2 + sub[2]^2 + sub[3]^2
end

local function remap(value, inMin, inMax, outMin, outMax)
	return outMin + (((value - inMin) / (inMax - inMin)) * (outMax - outMin))
end

function tick(dt)

	--[[if HasTag(vehicle,"lite") then
		BulletAge = 500
	end]]


	if health == true then
	if IsBodyBroken(gunbody) or GetBodyMass(hullbody) < hullmass * 0.95 or GetBodyMass(turretbody) < turretmass * 0.95 or HasTag(vehicle,"disabled") then		
		RemoveTag(vehicle,"okidokitracked")	
		RemoveTag(vehicle,"okidokiaa")	

		if HasTag(vehicle,"ak") then
			Delete(turretbody)
			Delete(hullbody)			
		end		
		health = false	
	end
	end

		for i=1, #nocollision do	 
			local nocollisions = nocollision[i]	
			SetShapeCollisionFilter(nocollisions, 4, 4)
		end	

		for i=1, #nocollision2 do	 
			local nocollisions2 = nocollision2[i]	
			SetShapeCollisionFilter(nocollisions2, 0, 0)
		end	

	if active == false then
		SetJointMotorTarget(jointx, 0,0.4)
		SetJointMotorTarget(jointy, 0,0.4)	
	else		
		SetJointMotorTarget(jointx, 0,0,0)
		SetJointMotorTarget(jointy, 0,0,0)		
	end


	gunT = GetBodyTransform(gunbody) ----gun transform

--DebugPrint(HasTag(vehicle,"off"))

	
	if GetPlayerVehicle() ~= 0 and health == true and HasTag(vehicle,"off") == false then

		if HasTag(vehicle,"explosive") then ---------------------------explosive shell check
			Explosive=true --yes
		else
			Explosive=false --yes		
		end	

		vehiclebody = GetVehicleBody(GetPlayerVehicle()) ---ma vehicle
		local x, y = GetBodyBounds(vehiclebody)	
		local boundsSize = VecSub(y, x)
		vehiclecenter1 = VecLerp(x, y, 0.5)	

		vehicleT = GetVehicleTransform(vehicle)			
		targetdis = VecLength(VecSub(vehicleT.pos,vehiclecenter1))		
		
-- laser beamage
		
		-- DEATH RAY WOBBLE: spreads with distance
        local t = GetTime() * 1

        -- math.clamp ensures it never gets wider than 4m, or tighter than 0.5m.
        local radius = math.clamp(150 / targetdis, 0, 0)

        -- the obler
        local wobble = Vec(

            math.sin(t) * radius, 

            math.cos(t * 0) * radius, 

            math.sin(t * 0) * radius

        )
		
		vehiclecenter = VecAdd(vehiclecenter1, wobble)
		
		if targetdis < detectrange and vehiclecenter1[2] > 5 and health == true then  --700
			active = true			
		else
			active = false		
		end

		if active == true then
			if targetdis < 130 then --100
				look = QuatLookAt(gunT.pos, vehiclecenter)	
		 		maxDist = VecLength(VecSub(gunT.pos,vehiclecenter))					
			else
				look = QuatLookAt(gunT.pos, vehiclecenter)
		 		maxDist = VecLength(VecSub(gunT.pos,vehiclecenter))						
			end			
			
			if HasTag(vehicle,"slow") then
				ConstrainOrientation(gunbody, 0, gunT.rot, look,0.5)	
			else
				ConstrainOrientation(gunbody, 0, gunT.rot, look)			
			end
			

		 	lookDir = TransformToParentVec(gunT, Vec(0, 0, -1))
			playervehicle = FindVehicle("",true)			
		 	QueryRejectVehicle(GetPlayerVehicle())			
			local hit, dist, normal, shape = QueryRaycast(gunT.pos, lookDir, maxDist)				 		
			hit_pos = VecAdd(gunT.pos, VecScale(lookDir, maxDist))		

			if targetdis < 130 then --100			
				targetaim = VecLength(VecSub(hit_pos,vehiclecenter))
			else
				targetaim = VecLength(VecSub(hit_pos,vehiclecenter))			
			end

			--DrawLine(gunT.pos,hit_pos)
			--DebugPrint(targetaim)
			if targetaim < 30 then
				if HasTag(vehicle,"zsu") or HasTag(vehicle,"gepard") or HasTag(vehicle,"gau") then
					SetTag(vehicle,"okidokitracked")
				end				
			else
				RemoveTag(vehicle,"okidokitracked")				
			end
			
			if targetaim < 10 and targetdis < firerange then	--450			
				fire = true
			else
				fire = false			
			end		
		end	



	elseif GetPlayerVehicle() == 0 or HasTag(vehicle,"off") then	
		RemoveTag(vehicle,"okidokitracked")	
		active = false
		fire = false -- Ensure firing turns off if the vehicle is disabled/inactive
	end
	
	-- PER-VEHICLE SYNC: Tag this specific vehicle if it should be firing
	if fire then
		SetTag(vehicle, "cram_firing")
	else
		RemoveTag(vehicle, "cram_firing")
	end

-----------------------DEBUG ----------------------------
	--DebugPrint(active)
	--DebugPrint(targetdis)
	--DebugPrint(maxDist)	
	
end