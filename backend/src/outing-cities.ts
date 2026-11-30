/**
 * 去哪玩的城市和区域。新增城市时在这里加一项，后台下拉和保存校验会一起生效。
 */
export const outingCities = [
  {
    city: '南京',
    areas: [
      '玄武区',
      '秦淮区',
      '建邺区',
      '鼓楼区',
      '浦口区',
      '栖霞区',
      '雨花台区',
      '江宁区',
      '六合区',
      '溧水区',
      '高淳区',
    ],
  },
] as const;

export function outingCityAreas(city: string): readonly string[] | undefined {
  return outingCities.find((item) => item.city === city)?.areas;
}
