/*
** Copyright (C) 2023 Victron Energy B.V.
** See LICENSE.txt for license information.
*/

import QtQuick
import Victron.VenusOS

Page {
	id: root

	property string bindPrefix
		property VeQuickItem sfkVBDeviceInstance: VeQuickItem {
		id: sfkVBDeviceInstance
		uid: "mqtt/sfksettings/0/SfkVBDeviceInstance"
	}
	
	// Dynamic MQTT path base
	property string mqttPrefix: "mqtt/battery/" + sfkVBDeviceInstance.value
	
	property VeQuickItem balancingLogicSelection: VeQuickItem {
		id: balancingLogicSelection
		uid: mqttPrefix + "/System/BalanceSeriesBatteries" }
	
	property VeQuickItem balanceSeriesBatteriesSelectionCheck: VeQuickItem {
		id: balanceSeriesBatteriesSelectionCheck
		uid: mqttPrefix + "/System/BalanceSeriesBatteriesCheck" }

	function isCelsius() {
		return Services.settings.temperatureUnit !== VenusOS.Units_Temperature_Fahrenheit;
	}

	function getDefaultOptions() {
		if (isCelsius()) {
			return [
				{ display: qsTr("%1 °C").arg(40), value: 40 },
				{ display: qsTr("%1 °C").arg(45), value: 45 },
				{ display: qsTr("%1 °C").arg(50), value: 50 }
			];
		} else {
			return [
				{ display: qsTr("%1 °F").arg(104), value: 40 },
				{ display: qsTr("%1 °F").arg(113), value: 45 },
				{ display: qsTr("%1 °F").arg(122), value: 50 }
			];
		}
	}

	GradientListView {
		model: ObjectModel {

			// ListSwitch {
			// 	text: "Enable Series Balance"
			// 	dataItem.uid: mqttPrefix + "/System/BalanceSeriesBatteriesCheck"
			// 	preferredVisible: true
			// 	updateDataOnClick:true
			// 	onClicked: {
			// 		if (!checked) {
			// 			// balanceSeriesBatteriesSelection.setValue("NO")
			// 			balanceSeriesBatteriesSelectionCheck.setValue(0)
			// 		}
			// 		else if(checked){
			// 			// balanceSeriesBatteriesSelection.setValue("YES")
			// 			balanceSeriesBatteriesSelectionCheck.setValue(1)
			// 		}
			// 	}
			// }

			ListSwitch {
				text:  "Enable Series Balance"
				dataItem.uid: mqttPrefix + "/System/BalanceSeriesBatteriesCheck"
				preferredVisible: dataItem.valid
			}

			ListNavigation {
				text: "Balancing Logic"
				preferredVisible: true
				onClicked: {
					Global.pageManager.pushPage("/pages/settings/devicelist/battery/PageSettingsVirtualBatteryBalanceSeriesLogicSelection.qml",
							{ "title": text, "bindPrefix": root.bindPrefix  })
				}
			}

			ListRadioButtonGroup {
				text: "Balance Temperature Limit"
				dataItem.uid: mqttPrefix + "/System/BalanceTemperatureLimit"
				optionModel: getDefaultOptions()		 
			}

			ListQuantity {
				//% "Capacity"
				text: "Balance Voltage Limit"
				dataItem.uid: mqttPrefix + "/Info/FloatCellVoltage"
				preferredVisible: dataItem.valid
				unit: VenusOS.Units_Volt_DC
			}

			ListRadioButtonGroup {
				text: "Final Balance Deviation"
				dataItem.uid: mqttPrefix + "/System/FinalBalanceVoltageDeviation"
				preferredVisible: dataItem.valid
				optionModel: [
					{ display: qsTr("%1mV %2").arg(30).arg("[DEFAULT]"), value:30},
					{ display: qsTr("%1mV").arg(40), value: 40 },
					{ display: qsTr("%1mV").arg(50), value: 50 },
					{ display: qsTr("%1mV").arg(60), value: 60 }
				]
			}

		}
	}
}
