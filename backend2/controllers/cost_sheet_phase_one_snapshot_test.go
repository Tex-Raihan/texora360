package controllers

import (
	"backend2/models"
	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"
	"testing"
)

func TestSaveSummaryPreservesApprovedPhaseOneComparison(t *testing.T) {
	for _, status := range []string{models.CostSheetStatusCeoApproved, models.CostSheetStatusApproved} {
		t.Run(status, func(t *testing.T) {
			original := &models.CostSheetPhaseOneComparison{OrderValue: 10000, Cogs: 3000, Lines: 2, Machines: 80}
			p := models.CostSheet{Order: models.Order{Status: status, Financials: datatypes.NewJSONType(models.Financials{PhaseOneComparison: original})}}
			applySaveSummary(&p, costSheetSaveSummary{TotalCost: 9000, PhaseOneComparison: &models.CostSheetPhaseOneComparison{Cogs: 9000}})
			require.Equal(t, original, p.Financials.Data().PhaseOneComparison)
			require.Equal(t, 0.0, p.Financials.Data().TotalCost)
			require.Equal(t, 9000.0, p.Financials.Data().PhaseTwo.TotalCost)
		})
	}
}

func TestApprovedSaveRoutesAllRevisionFiguresToPhaseTwo(t *testing.T) {
	original := models.Financials{
		Fob: 10, Cm: 6.7, CmPercent: 67, TotalCost: 3000,
		TotalCmValue: 6700, PerPcsCm: 6.7, PerDznCm: 80.4,
		TotalMC: 80, ProductionDays: 2, AvgProduction: 600,
		Commercial: 0.2, Buying: 0.1, McEarningPerDay: 100.5,
	}
	for _, status := range []string{models.CostSheetStatusCeoApproved, models.CostSheetStatusApproved} {
		p := models.CostSheet{Order: models.Order{Status: status, Financials: datatypes.NewJSONType(original)}}
		commercial, buying := 0.4, 0.1
		summary := costSheetSaveSummary{Fob: 12, Cm: 8.5, CmPercent: 70.83,
			TotalCost: 3500, TotalCmValue: 8500, PerPcsCm: 8.5, PerDznCm: 102,
			TotalMC: 80, ProductionDays: 3, AvgProduction: 500,
			McEarningPerDay: 127.5, Commercial: &commercial, Buying: &buying,
			PhaseTwoComparison: &models.CostSheetPhaseTwoComparison{OrderValue: 12000, Cm: 8500},
		}
		applySaveSummary(&p, summary)
		saved := p.Financials.Data()
		require.Equal(t, 12.0, saved.PhaseTwo.Fob)
		require.Equal(t, 8500.0, saved.PhaseTwo.TotalCmValue)
		require.Equal(t, 12000.0, saved.PhaseTwo.Comparison.OrderValue)
		require.Nil(t, saved.PhaseTwo.Comparison.Cogs)
		saved.PhaseTwo = nil
		require.Equal(t, original, saved)
		applyOrderToCostSheet(&p, models.OrderBook{Fob: 12, PlanedLine: 9, Smv: 30}, nil)
		require.Equal(t, 0, p.Qty)
		require.Equal(t, 0, p.Plannedline)
		require.Equal(t, 0.0, p.SMV)
	}
}

func TestSaveSummaryCapturesDraftPhaseOneComparison(t *testing.T) {
	p := models.CostSheet{Order: models.Order{Status: models.CostSheetStatusDraft}}
	snapshot := &models.CostSheetPhaseOneComparison{OrderValue: 10000, Cogs: 3000}
	applySaveSummary(&p, costSheetSaveSummary{PhaseOneComparison: snapshot})
	require.Equal(t, snapshot, p.Financials.Data().PhaseOneComparison)
	snapshot.Cogs = 9999
	require.Equal(t, 3000.0, p.Financials.Data().PhaseOneComparison.Cogs)
	applySaveSummary(&p, costSheetSaveSummary{})
	require.Equal(t, 3000.0, p.Financials.Data().PhaseOneComparison.Cogs)
}
