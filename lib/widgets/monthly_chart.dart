import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/currency_config.dart';
import '../models/financial_transaction.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';

class MonthlyIncomeExpenseChart extends StatelessWidget {
  final List<MonthlyCashFlow> data;
  final CurrencyConfig currency;

  const MonthlyIncomeExpenseChart({
    super.key,
    required this.data,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    double maxValue = 0;
    for (final entry in data) {
      if (entry.income > maxValue) maxValue = entry.income;
      if (entry.expense > maxValue) maxValue = entry.expense;
    }
    final hasData = maxValue > 0;
    final chartMax = hasData ? maxValue * 1.25 : 100.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'الدخل مقابل المصاريف',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Row(
                  children: const [
                    _LegendDot(color: AppColors.income, label: 'الدخل'),
                    SizedBox(width: 12),
                    _LegendDot(color: AppColors.expense, label: 'المصاريف'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'آخر 6 أشهر',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 210,
              child: hasData
                  ? Directionality(
                      textDirection: TextDirection.ltr,
                      child: BarChart(
                        BarChartData(
                          maxY: chartMax,
                          minY: 0,
                          alignment: BarChartAlignment.spaceAround,
                          barTouchData: BarTouchData(
                            enabled: true,
                            touchTooltipData: BarTouchTooltipData(
                              getTooltipColor: (_) => AppColors.textPrimary,
                              tooltipPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              getTooltipItem:
                                  (group, groupIndex, rod, rodIndex) {
                                final item = data[group.x];
                                final isIncome = rodIndex == 0;
                                return BarTooltipItem(
                                  '${AppFormatters.shortArabicMonth(item.month)}\n'
                                  '${isIncome ? "الدخل" : "المصاريف"}: '
                                  '${AppFormatters.formatMoney(rod.toY, currency)}',
                                  TextStyle(
                                    color: isIncome
                                        ? const Color(0xFF6EE7B7)
                                        : const Color(0xFFFCA5A5),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                                );
                              },
                            ),
                          ),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: chartMax / 4,
                            getDrawingHorizontalLine: (_) => const FlLine(
                              color: AppColors.border,
                              strokeWidth: 1,
                              dashArray: [4, 4],
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 44,
                                interval: chartMax / 4,
                                getTitlesWidget: (value, meta) {
                                  if (value == 0) {
                                    return const Text(
                                      '0',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: AppColors.textMuted,
                                      ),
                                    );
                                  }
                                  return Text(
                                    AppFormatters.formatCompact(value),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppColors.textMuted,
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 30,
                                getTitlesWidget: (value, meta) {
                                  final idx = value.toInt();
                                  if (idx < 0 || idx >= data.length) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      AppFormatters.shortArabicMonth(
                                        data[idx].month,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          barGroups: List.generate(data.length, (index) {
                            final item = data[index];
                            return BarChartGroupData(
                              x: index,
                              barsSpace: 4,
                              barRods: [
                                BarChartRodData(
                                  toY: item.income,
                                  width: 11,
                                  color: AppColors.income,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(5),
                                  ),
                                ),
                                BarChartRodData(
                                  toY: item.expense,
                                  width: 11,
                                  color: AppColors.expense,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(5),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    )
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(
                            Icons.bar_chart_rounded,
                            size: 46,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'لا توجد حركات مالية لعرض الرسم البياني',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'ابدأ بتسجيل مبيعات أو مصاريف أو حمل بيانات تجريبية من الإعدادات',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
