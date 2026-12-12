--!strict
-- 게임패스와 개발자 상품. id가 0이면 아직 만들지 않은 것으로 보고 화면에도 안 띄운다.
-- 게임패스는 크리에이터 대시보드(또는 Open Cloud)에서 만들고, 나온 번호를 여기에 적는다.
local Passes = {
	-- 낙곱새 2배: 냄비 클릭, 초당 생산, 꺼 둔 동안 벌기, 황금 낙곱새, 바다 원정, 밭·목장까지 모든 수입이 2배
	double = { id = 2104438333, multiplier = 2, price = 199 },
	-- 로벅스 칭호 (Titles.luau의 pass 이름과 같다)
	titleGold = { id = 0, price = 99 },
	titleKing = { id = 0, price = 199 },
	-- 가구 꾸러미 (DecorData.lua의 unlock.pass 이름과 같다): 사면 그 스타일 가구를 낙곱새 없이 마음껏 놓는다
	hanokSet = { id = 0, price = 149 },
	-- 개발자 상품(여러 번 살 수 있음): 환생 건너뛰기. 낙곱새·건물은 그대로 두고 환생 횟수만 1 올린다.
	-- 개발자 상품은 크리에이터 대시보드 → 수익 창출 → 개발자 상품에서 만든다.
	rebirthSkip = { id = 0, price = 49, product = true },
}

return table.freeze(Passes)
