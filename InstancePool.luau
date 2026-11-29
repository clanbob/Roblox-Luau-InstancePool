--[[
	INSTANCE POOL

	Core Methods:
		:SetInstanceCreator(fn)
			Sets a function used to create new instances when the pool is empty.

		:Acquire(override_acquire_fn?)
			Gets an instance from the pool (or creates one if needed).

		:Return(instance, override_return_fn?)
			Returns an instance back to the pool (parents it to nil).

		:Clear()
			Destroys all currently pooled instances and clears the pool.

		:Destroy()
			Cleans up the pool, cancels timers, disconnects signals, and destroys pooled instances.

	Events / Hooks:
		:ListenToAcquire(fn)
		:ListenToReturn(fn)
			Signal-based listeners for acquire/return events.

		:OnAcquire(fn)
		:OnReturn(fn)
			Direct callback hooks for acquire/return.
			Used to modify instances when returned/acquired, before being return or acquired.

	Notes:
		- Returned instances are automatically unparented (Parent = nil)
		- Instances should not be used while in the pool
		- Creator function must return a valid Instance

	Author:
		TheRoyalDrew
]]


local Signal = require(game.ReplicatedStorage.EventHandlers.GoodSignal)

local InstancePool = {}
InstancePool.__index = InstancePool

function InstancePool:ListenToReturn(fn: (Instance: Instance) -> ()): gs_connection
	if not self.return_signal then
		self.return_signal = Signal.new()
	end

	return self.return_signal:Connect(fn)
end

function InstancePool:ListenToAcquire(fn: (Instance: Instance) -> ()): gs_connection
	if not self.acquire_signal then
		self.acquire_signal = Signal.new()
	end

	return self.acquire_signal:Connect(fn)
end


-- Functions runs synchronous before the instance is returned
-- back to the pool, this allows modfiying the instance before
-- it is given to the next Acquire call.
function InstancePool:OnReturn(fn: (Instance: Instance) -> ())
	self.on_return = fn
end


-- Functions runs synchronous before the instance is given
-- to the caller, this allows modfiying the instance before
-- it is given
function InstancePool:OnAcquire(fn: (Instance: Instance) -> ())
	self.on_acquire = fn
end

function InstancePool:SetInstanceCreator(fn: (...any) -> Instance)
	self.create_fn = fn
end

-- args will be pased into the creater fn
function InstancePool:Acquire(...): Instance
	local item = self.items[#self.items]
	local came_from_pool = item ~= nil

	if not item and self.create_fn then
		item = self.create_fn(...)
		assert(typeof(item) == "Instance", "Instance creator must return an Instance")
	end

	if item then
		if came_from_pool then
			self.items[#self.items] = nil
			self.in_pool[item] = nil

			if self.idle_objects then
				local thread = self.idle_objects[item]
				if thread then
					task.cancel(thread)
					self.idle_objects[item] = nil
				end
			end
		end

		if self.on_acquire then
			self.on_acquire(item)
		end

		if self.acquire_signal then
			self.acquire_signal:Fire(item)
		end

		return item
	end

	return nil
end

function InstancePool:Return(instance: Instance)

	assert(typeof(instance) == "Instance", "object is not an instance")
	if self.in_pool[instance] then
		return
	end

	instance.Parent = nil

	self.items[#self.items + 1] = instance
	self.in_pool[instance] = true

	if self.idle_time then
		self.idle_objects[instance] = task.delay(self.idle_time, function()
			local index = table.find(self.items, instance)
			if index then
				table.remove(self.items, index)
			end

			self.in_pool[instance] = nil
			self.idle_objects[instance] = nil

			instance:Destroy()
		end)
	end

	if self.on_return then
		self.on_return(instance)
	end

	if self.return_signal then
		self.return_signal:Fire(instance)
	end
end

function InstancePool:LinkInstancesToPoolLife(instance : Instance)
	if not self.links then
		self.links = {}
	end

	table.insert(self.links,
		instance.Destroying:Once(function()
			self:Destroy()
		end)
	)
end

function InstancePool:Destroy()
	if self.return_signal then
		self.return_signal:DisconnectAll()
	end

	if self.acquire_signal then
		self.acquire_signal:DisconnectAll()
	end

	if self.links then
		for _, connetions in ipairs(self.links) do
			connetions:Disconnect()
		end
	end

	if self.idle_time then
		for _, call_backs_tasks in pairs(self.idle_objects) do
			task.cancel(call_backs_tasks)
		end
	end

	self:Clear()

	table.clear(self)
	setmetatable(self, nil)
end

function InstancePool:Clear(dont_destroy_instances: boolean?)
	if self.idle_objects then
		for _, call_backs_tasks in pairs(self.idle_objects) do
			task.cancel(call_backs_tasks)
		end

		table.clear(self.idle_objects)
	end

	if not dont_destroy_instances then
		for _, instance in ipairs(self.items) do
			instance:Destroy()
		end
	end

	table.clear(self.items)
	table.clear(self.in_pool)
end

function InstancePool.New(idle_time: number?)
	return setmetatable({
		create_fn = nil,
		on_return = nil,
		on_acquire = nil,

		return_signal = nil,
		acquire_signal = nil,

		idle_time = idle_time,
		idle_objects = if idle_time then {} else nil,

		links = nil,

		items = {},
		in_pool = {},
	}, InstancePool)
end

-- KeyedPool

local KeyedPool = {}
KeyedPool.__index = KeyedPool

function KeyedPool:Destroy(instance: Instance)
	for key, pool in pairs(self.pools) do
		pool:Destroy()
	end

	table.clear(self)
	setmetatable(self, nil)
end

function KeyedPool:ClearAll()
	for key, pool in pairs(self.pools) do
		pool:Clear()
	end
end

function KeyedPool:GetPool(key : string): InstancePool
	if self.pools[key] then
		return self.pools[key]
	end

	local pool = InstancePool.New(self.IdleTime)
	self.pools[key] = pool
	return pool
end

function KeyedPool.New(idle_time: number?)
	local self = setmetatable({
		pools = {},

		IdleTime = idle_time
	}, KeyedPool)

	return self
end


local Public = {}

function Public.New(idle_time: number?): InstancePool
	return InstancePool.New(idle_time)
end

function Public.NewByKey(idle_time : number)
	return KeyedPool.New(idle_time)
end

type gs_connection = {
	Disconnect: (self: gs_connection) -> (),
}

export type KeyedPool = {
	GetPool: (self: KeyedPool, key: string) -> InstancePool,
	Destroy: (self: KeyedPool) -> (),
	ClearAll: (self: KeyedPool) -> (),
}

export type InstancePool = {
	ListenToReturn: (self: InstancePool, fn: (Instance: Instance) -> ()) -> gs_connection,
	ListenToAcquire: (self: InstancePool, fn: (Instance: Instance) -> ()) -> gs_connection,
	OnReturn: (self: InstancePool, fn: (Instance: Instance) -> ()) -> (),
	OnAcquire: (self: InstancePool, fn: (Instance: Instance) -> ()) -> (),
	SetInstanceCreator: (self: InstancePool, fn: (...any) -> Instance) -> (),
	Acquire: (self: InstancePool, ...any) -> Instance?,
	Return: (self: InstancePool, instance: Instance) -> (),
	LinkInstancesToPoolLife: (self: InstancePool, instance: Instance) -> (),
	Clear: (self: InstancePool) -> (),
	Destroy: (self: InstancePool) -> (),
}

return Public
