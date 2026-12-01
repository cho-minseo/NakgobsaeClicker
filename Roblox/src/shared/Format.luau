-- 숫자·문구 표시. Unity NumberFormatter와 같은 규칙 (100만부터 만·억·조 / million·billion).
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")

local Format = {}

local KOREAN_UNITS = { "", "만", "억", "조", "경", "해", "자", "양", "구", "간", "정", "재", "극" }
local ENGLISH_UNITS = {
	"", "thousand", "million", "billion", "trillion", "quadrillion", "quintillion",
	"sextillion", "septillion", "octillion", "nonillion", "decillion",
}

local english: boolean? = nil

-- 한국어 계정·기기면 한국어, 아니면 영어
function Format.isEnglish(): boolean
	if english == nil then
		local locale = ""
		local player = Players.LocalPlayer
		local ok, result = pcall(function()
			return if player then player.LocaleId else LocalizationService.RobloxLocaleId
		end)
		if ok and result then
			locale = result
		end
		english = string.sub(string.lower(locale), 1, 2) ~= "ko"
		-- Studio 테스트 전용: 편집 화면에서 workspace:SetAttribute("DebugLanguage", "en" 또는 "ko")를 해 두고 실행
		local forced = if game:GetService("RunService"):IsStudio() then workspace:GetAttribute("DebugLanguage") else nil
		if forced == "en" or forced == "ko" then
			english = forced == "en"
		end
	end
	return english :: boolean
end

-- 서버처럼 플레이어가 정해지지 않은 곳에서 언어를 못박는다 (리더보드는 모두가 같이 보므로 한국어).
function Format.setEnglish(value: boolean)
	english = value
end

function Format.t(korean: string, englishText: string?): string
	if Format.isEnglish() and englishText and englishText ~= "" then
		return englishText
	end
	return korean
end

local function commas(n: number): string
	local s = tostring(math.floor(n))
	local result = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
end

local function trim(s: string): string
	-- "12.50" → "12.5", "12.00" → "12"
	return (s:gsub("%.?0+$", ""))
end

function Format.number(value: number, allowDecimals: boolean?): string
	if value ~= value or value == math.huge then
		return "∞"
	end
	if value < 0 then
		return "-" .. Format.number(-value, allowDecimals)
	end
	if value < 1e6 then
		if allowDecimals and value < 100 and value ~= math.floor(value) then
			return trim(string.format("%.1f", value))
		end
		return commas(value)
	end
	if Format.isEnglish() then
		local group = math.floor(math.log10(value) / 3)
		if group >= #ENGLISH_UNITS then
			return string.format("%.3e", value)
		end
		return trim(string.format("%.3f", value / 1000 ^ group)) .. " " .. ENGLISH_UNITS[group + 1]
	end
	local group = math.floor(math.log10(value) / 4)
	if group >= #KOREAN_UNITS then
		return string.format("%.3e", value)
	end
	local mantissa = value / 10000 ^ group
	local whole = math.floor(mantissa)
	local text = commas(whole)
	local fraction = trim(string.format("%.2f", mantissa - whole))
	if fraction ~= "0" and fraction ~= "1" then
		text ..= string.sub(fraction, 2)
	end
	return text .. KOREAN_UNITS[group + 1]
end

return Format
