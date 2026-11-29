# Roblox Luau InstancePool

`InstancePool.luau` reuses Roblox instances instead of creating and destroying them over and over. It suits things that are made often and live briefly: projectiles, VFX parts, UI rows, sounds.

- **InstancePool**: one pool of interchangeable instances, with optional idle expiry.
- **KeyedPool**: a set of pools looked up by key, such as one pool per effect name.

---

## Install

### Wally

```toml
[dependencies]
InstancePool = "clanbob/instance-pool@0.1.0"
```

```luau
local InstancePool = require(ReplicatedStorage.Packages.InstancePool)
```

### Rojo or by hand

Sync this repo with Rojo (`default.project.json` builds a ModuleScript named `InstancePool` with `GoodSignal` inside it) or recreate that layout by hand. Then put the [Thread](https://github.com/clanbob/Luau-Thread-Pool) module **next to** `InstancePool` under the name `Thread`.

### Bundled GoodSignal

`src/GoodSignal.luau` is a modified copy of [GoodSignal](https://devforum.roblox.com/t/lua-signal-class-comparison-optimal-goodsignal-class/1387063) by stravant (MIT), used for `ListenToAcquire` and `ListenToReturn`. It runs handlers on the Thread pool and adds `Signal:Destroy()` and `Signal:FireDefered()`.

---

## Quick start

```luau
local InstancePool = require(path.To.InstancePool)

local bullet_pool = InstancePool.New(30) -- pooled bullets unused for 30s are destroyed

bullet_pool:SetInstanceCreator(function()
	return ReplicatedStorage.Bullet:Clone()
end)

bullet_pool:OnReturn(function(bullet)
	bullet.AssemblyLinearVelocity = Vector3.zero
end)

local bullet = bullet_pool:Acquire()
bullet.Parent = workspace

task.delay(2, function()
	bullet_pool:Return(bullet)
end)
```

---

## API reference

### Module

| Function | What it does |
| --- | --- |
| `InstancePool.New(idle_time?) -> InstancePool` | Creates a pool. With `idle_time`, an instance left in the pool that long is destroyed. |
| `InstancePool.NewByKey(idle_time?) -> KeyedPool` | Creates a keyed pool; each pool it makes uses `idle_time`. |

### InstancePool

| Method | What it does |
| --- | --- |
| `pool:SetInstanceCreator(fn)` | Sets the function that makes a new instance when the pool is empty. It must return an `Instance`. |
| `pool:Acquire(...) -> Instance?` | Takes the most recently returned instance, or calls the creator with `...` if the pool is empty. Returns `nil` if the pool is empty and no creator is set. |
| `pool:Return(instance)` | Unparents the instance and puts it back. Returning an instance that is already in the pool does nothing. |
| `pool:OnAcquire(fn)` | `fn(instance)` runs synchronously before `Acquire` hands an instance out. One per pool. |
| `pool:OnReturn(fn)` | `fn(instance)` runs synchronously when an instance is returned, so you can reset it. One per pool. |
| `pool:ListenToAcquire(fn) -> Connection` | Signal listener for every acquire. Any number of them. |
| `pool:ListenToReturn(fn) -> Connection` | Signal listener for every return. |
| `pool:LinkInstancesToPoolLife(instance)` | Destroys the pool when `instance` is destroyed. |
| `pool:Clear(dont_destroy_instances?)` | Empties the pool and cancels idle timers. Pooled instances are destroyed unless `dont_destroy_instances` is `true`. |
| `pool:Destroy()` | Disconnects listeners and links, cancels timers, destroys pooled instances, and clears the pool. |

### KeyedPool

| Method | What it does |
| --- | --- |
| `keyed:GetPool(key) -> InstancePool` | Returns the pool for `key`, creating it on first use. |
| `keyed:ClearAll()` | Clears every pool. |
| `keyed:Destroy()` | Destroys every pool and the keyed pool. |

```luau
local effect_pools = InstancePool.NewByKey(20)

local spark_pool = effect_pools:GetPool("Spark")
spark_pool:SetInstanceCreator(function()
	return ReplicatedStorage.Effects.Spark:Clone()
end)
```

---

## Notes

- Returned instances are unparented (`Parent = nil`).
- Don't use an instance while it is in the pool, and don't destroy it yourself; return it instead.
- Instances already handed out are not tracked. `Clear` and `Destroy` only affect instances in the pool.

## License

MIT. See `LICENSE`. The bundled GoodSignal is MIT-licensed by stravant.

## Author

TheRoyalDrew
