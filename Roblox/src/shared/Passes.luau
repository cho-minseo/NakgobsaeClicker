--!strict
-- 게임패스. id가 0이면 아직 만들지 않은 것으로 보고 화면에도 안 띄운다.
-- 게임패스는 크리에이터 대시보드(또는 Open Cloud)에서 만들고, 나온 번호를 여기에 적는다.
local Passes = {
	-- 낙곱새 2배: 냄비 클릭, 초당 생산, 꺼 둔 동안 벌기, 황금 낙곱새, 바다 원정, 밭·목장까지 모든 수입이 2배
	double = { id = 2104438333, multiplier = 2, price = 199 },
}

return table.freeze(Passes)
