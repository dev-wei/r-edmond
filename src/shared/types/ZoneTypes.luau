--!strict

export type ZoneDefinition = {
	displayName: string,
	center: Vector3,
	size: Vector3,
	description: string,
}

export type ZoneRuntime = {
	playersInZone: { string },
	isActive: boolean,
}

return nil
