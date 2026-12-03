--!strict
-- 배경 음악. 로블록스 크리에이터 스토어의 무료 음악(로블록스가 라이선스를 받은 곡)을 쓴다.
-- id가 0이면 그 장소는 조용하다. 곡을 바꾸려면 id만 바꾸면 된다.
local MusicData = {}

export type Track = { id: number, volume: number, name: string }

MusicData.tracks = {
	town = { id = 1839578771, volume = 0.35, name = "Charming View Ukulele" }, -- 광장·가게 (동네)
	sea = { id = 114636751462937, volume = 0.3, name = "Summer Beach Party" }, -- 바다 길
	farm = { id = 1839153617, volume = 0.35, name = "Banjo Dance" }, -- 시골 장터
} :: { [string]: Track }

MusicData.FADE_SECONDS = 1.5

-- 서 있는 자리로 장소를 정한다. 바다는 x 900보다 동쪽, 시골 장터는 x -900보다 서쪽.
function MusicData.zoneAt(position: Vector3): string
	if position.X > 900 then
		return "sea"
	elseif position.X < -900 then
		return "farm"
	end
	return "town"
end

return MusicData
