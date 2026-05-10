--!strict

export type PlayerSaveData = {
	coins: number,
	inventory: { string },
	visitedZones: { string },
	firstJoinTimestamp: number,
}

export type PlayerState = {
	displayName: string,
	coins: number,
	inventory: { string },
	currentZone: string?,
}

return nil
