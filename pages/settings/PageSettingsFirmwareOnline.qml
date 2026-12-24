/*
** Copyright (C) 2023 Victron Energy B.V.
** See LICENSE.txt for license information.
*/

import QtQuick
import QtQuick.Templates as T
import Victron.VenusOS

Page {
	id: root

	readonly property bool _updateAvailable: !!Global.firmwareUpdate.onlineAvailableVersion && !Global.firmwareUpdate.checkingForUpdate

	// The chosen beta feed is an option even when the beta feed list does not include it, so that its
	// id is shown instead of "Unknown".
	readonly property var _betaFeedOptions: !betaFeedItem.valid || Global.firmwareUpdate.betaFeedOptions.some(option => option.value === betaFeedItem.value)
		? Global.firmwareUpdate.betaFeedOptions
		: Global.firmwareUpdate.betaFeedOptions.concat({ display: betaFeedItem.value, value: betaFeedItem.value })

	// After the user picks a feed, check for updates, because the available version is still from the
	// old feed, and on Beta release the check also lists the beta feeds. Wait until the setting has
	// the picked value, because the check reads the setting, and until any running check has ended,
	// because a second check does not run at the same time.
	property VeQuickItem _pickedItem
	property var _pickedValue

	readonly property string sfkServiceUid: BackendConnection.serviceUidForType("sfksettings")
	readonly property bool sfkCompatibilityReady: sfkCompatibilityCheck.valid && sfkCompatibilityResult.valid
	property bool sfkCheckingCompatibility: false
	property string sfkCompatibilityRequestId
	property string sfkTargetVersion

	function checkSfkCompatibility() {
		if (sfkCheckingCompatibility) {
			return
		}

		// Keep the normal Venus update flow when the SFK service is not installed.
		if (!sfkFirmwareVersion.valid) {
			Global.firmwareUpdate.installUpdate(VenusOS.Firmware_UpdateType_Online)
			return
		}

		if (!sfkCompatibilityReady) {
			Global.dialogLayer.open(sfkCompatibilityErrorDialogComponent)
			return
		}

		sfkTargetVersion = Global.firmwareUpdate.onlineAvailableVersion
		sfkCompatibilityRequestId = Date.now().toString() + "-" + Math.random().toString()
		sfkCheckingCompatibility = true
		sfkCompatibilityTimeout.restart()

		sfkCompatibilityCheck.setValue(JSON.stringify({
			requestId: sfkCompatibilityRequestId,
			version: sfkTargetVersion
		}))
	}

	function handleSfkCompatibilityResult() {
		if (!sfkCheckingCompatibility || !sfkCompatibilityResult.valid) {
			return
		}

		var response
		try {
			response = JSON.parse(sfkCompatibilityResult.value)
		} catch (error) {
			return
		}

		// Ignore old results and responses belonging to another request or target version.
		if (!response || response.requestId !== sfkCompatibilityRequestId || response.version !== sfkTargetVersion) {
			return
		}

		var compatible = false
		var checkFailed = false

		if (response.status === "compatible") {
			compatible = true
		} else if (response.status === "unavailable") {
			compatible = false
		} else {
			checkFailed = true
		}

		sfkCompatibilityTimeout.stop()
		sfkCheckingCompatibility = false

		if (checkFailed || !sfkCompatibilityReady || !sfkFirmwareVersion.valid
				|| sfkTargetVersion !== Global.firmwareUpdate.onlineAvailableVersion) {
			Global.dialogLayer.open(sfkCompatibilityErrorDialogComponent)
		} else {
			Global.dialogLayer.open(sfkCompatibilityDialogComponent, {
				compatible: compatible,
				version: sfkTargetVersion
			})
		}
	}

	function _checkWhenSet(item, value) {
		_pickedItem = item
		_pickedValue = value
		_startPendingCheck()
	}

	function _startPendingCheck() {
		if (_pickedItem && _pickedItem.value === _pickedValue && !Global.firmwareUpdate.busy) {
			_pickedItem = null
			Global.firmwareUpdate.checkForUpdate(VenusOS.Firmware_UpdateType_Online)
		}
	}

	onIsCurrentPageChanged: {
		if (!isCurrentPage) {
			sfkCheckingCompatibility = false
			sfkCompatibilityTimeout.stop()
		}
	}

	Connections {
		target: Global.firmwareUpdate

		// Let FirmwareUpdate handle the end of the previous check first.
		function onBusyChanged() {
			Qt.callLater(root._startPendingCheck)
		}
	}

	VeQuickItem {
		id: sfkFirmwareVersion
		uid: root.sfkServiceUid + "/FirmwareVersion"
	}

	VeQuickItem {
		id: sfkCompatibilityCheck
		uid: root.sfkServiceUid + "/System/SFKVenusCompatibilityCheck"
	}

	VeQuickItem {
		id: sfkCompatibilityResult
		uid: root.sfkServiceUid + "/System/SFKVenusCompatibilityResult"
		onValueChanged: root.handleSfkCompatibilityResult()
	}

	VeQuickItem {
		id: largeImageSupport
		uid: Services.platform.serviceUid + "/Firmware/LargeImageSupport"
	}

	VeQuickItem {
		id: releaseTypeItem
		uid: Services.settings.serviceUid + "/Settings/System/ReleaseType"
		onValueChanged: root._startPendingCheck()
	}

	VeQuickItem {
		id: betaFeedItem
		uid: Services.settings.serviceUid + "/Settings/System/BetaFeed"
		onValueChanged: root._startPendingCheck()
	}

	Timer {
		id: sfkCompatibilityTimeout
		interval: 30000
		onTriggered: {
			root.sfkCheckingCompatibility = false
			Global.dialogLayer.open(sfkCompatibilityErrorDialogComponent)
		}
	}

	Component {
		id: sfkCompatibilityDialogComponent

		ModalWarningDialog {
			property bool compatible: false
			property string version

			title: qsTr("SFK driver compatibility")
			icon.source: "qrc:/images/sfk_logo_fw.png"
			icon.color: "transparent"
			description: compatible
					? qsTr("A compatible SFK driver is available for Venus OS %1. You can proceed with the Venus OS update.").arg(version)
					: qsTr("No compatible SFK driver is available for Venus OS %1. Please check again when new SFK releases are available.").arg(version)
			dialogDoneOptions: compatible ? VenusOS.ModalDialog_DoneOptions_OkAndCancel : VenusOS.ModalDialog_DoneOptions_OkOnly
			acceptText: compatible ? qsTr("Proceed") : CommonWords.ok
			canAccept: !compatible || (root._updateAvailable && !Global.firmwareUpdate.busy
					&& version === Global.firmwareUpdate.onlineAvailableVersion
					&& sfkFirmwareVersion.valid && root.sfkCompatibilityReady)

			onClosed: {
				if (result === T.Dialog.Accepted && compatible && canAccept) {
					Global.firmwareUpdate.installUpdate(VenusOS.Firmware_UpdateType_Online)
				}
			}
		}
	}

	Component {
		id: sfkCompatibilityErrorDialogComponent

		ModalWarningDialog {
			title: qsTr("Unable to check SFK driver compatibility")
			icon.source: "qrc:/images/sfk_logo_fw.png"
			icon.color: "transparent"
			description: qsTr("The compatibility check could not be completed. Check your connection and SFK service, then try again.")
			dialogDoneOptions: VenusOS.ModalDialog_DoneOptions_OkOnly
		}
	}

	GradientListView {
		model: ListItemComponentModel {

			ListItemComponent {
				ListRadioButtonGroup {
					//% "Auto update"
					text: qsTrId("settings_auto_update")
					dataItem.uid: Services.settings.serviceUid + "/Settings/System/AutoUpdate"
					writeAccessLevel: VenusOS.User_AccessType_User
					optionModel: [
						{ display: CommonWords.disabled, value: VenusOS.Firmware_AutoUpdate_Disabled },
						{ display: CommonWords.firmware_check_only, value: VenusOS.Firmware_AutoUpdate_CheckOnly },
						{ display: CommonWords.firmware_check_and_update, value: VenusOS.Firmware_AutoUpdate_CheckAndUpdate, readOnly: Services.platform.isContainer }
					]
				}
			}

			ListItemComponent {
				ListRadioButtonGroup {
					//% "Update feed"
					text: qsTrId("settings_update_feed")
					dataItem: releaseTypeItem
					optionModel: [
						{ display: CommonWords.firmware_official_release, value: FirmwareUpdater.FirmwareRelease },
						{ display: CommonWords.firmware_beta_release, value: FirmwareUpdater.FirmwareCandidate },
						{ display: CommonWords.firmware_testing_internal, value: FirmwareUpdater.FirmwareTesting, readOnly: !Services.settings.canAccess(VenusOS.User_AccessType_Service) },
						{ display: CommonWords.firmware_develop_internal, value: FirmwareUpdater.FirmwareDevelop, readOnly: true },
					]

					onOptionClicked: function(index) {
						root._checkWhenSet(dataItem, optionModel[index].value)
					}
				}
			}

			ListItemComponent {
				// Only a GX that has the BetaFeed setting supports beta feeds other than the regular beta.
				preferredVisible: releaseTypeItem.value === FirmwareUpdater.FirmwareCandidate && betaFeedItem.valid

				ListRadioButtonGroup {
					//% "Beta release feed"
					text: qsTrId("settings_firmware_beta_feed")
					dataItem: betaFeedItem
					optionModel: root._betaFeedOptions
					showOptionCaptionSeparator: true
					optionFooter: PrimaryListLabel {
						preferredVisible: text.length > 0
						text: {
							if (Global.firmwareUpdate.state === FirmwareUpdater.Checking) {
								//% "Checking for beta feeds..."
								return qsTrId("settings_firmware_checking_for_beta_feeds")
							}
							if (Global.firmwareUpdate.betaFeedsUnavailable) {
								//% "Could not get the beta feeds. Check the internet connection, then try again."
								return qsTrId("settings_firmware_beta_feeds_unavailable")
							}
							return ""
						}
					}

					onOptionClicked: function(index) {
						root._checkWhenSet(dataItem, optionModel[index].value)
					}
				}
			}

			ListItemComponent {
				preferredVisible: largeImageSupport.value === 1 && !Services.platform.isContainer

				ListRadioButtonGroup {
					text: CommonWords.image_type
					dataItem.uid: Services.settings.serviceUid + "/Settings/System/ImageType"
					optionModel: [
						{ display: CommonWords.firmware_type_normal, value: FirmwareUpdater.ImageTypeNormal },
						{ display: CommonWords.firmware_type_large, value: FirmwareUpdater.ImageTypeLarge },
					]
				}
			}

			ListItemComponent {
				ListFirmwareCheckButton {
					//% "Check for updates"
					text: qsTrId("settings_firmware_check_for_updates")
					updateType: VenusOS.Firmware_UpdateType_Online
				}
			}

			ListItemComponent {
				preferredVisible: root._updateAvailable && !Services.platform.isContainer

				ListButton {
					//% "Update available"
					text: qsTrId("settings_firmware_update_available")
					secondaryText: {
						if (root.sfkCheckingCompatibility) {
							return qsTr("Checking SFK driver compatibility...")
						} else if (Global.firmwareUpdate.state === FirmwareUpdater.DownloadingAndInstalling) {
							if (progress.value) {
								//: Firmware update progress. %1 = firmware version, %2 = current update progress
								//% "Installing %1 %2%"
								return qsTrId("settings_firmware_online_installing_progress").arg(Global.firmwareUpdate.onlineAvailableVersion).arg(progress.value)
							}
							//: %1 = firmware version
							//% "Installing %1..."
							return qsTrId("settings_firmware_online_installing").arg(Global.firmwareUpdate.onlineAvailableVersion)
						} else {
							return CommonWords.update_to_version.arg(Global.firmwareUpdate.onlineAvailableVersion)
						}
					}

					interactive: !Global.firmwareUpdate.busy && !root.sfkCheckingCompatibility
					writeAccessLevel: VenusOS.User_AccessType_User
					onClicked: {
						root.checkSfkCompatibility()
					}

					VeQuickItem {
						id: progress
						uid: Services.platform.serviceUid + "/Firmware/Progress"
					}
				}
			}

			ListItemComponent {
				preferredVisible: root._updateAvailable && Services.platform.isContainer

				ListInfoLabel {
					//: %1 = firmware version
					//% "%1 is available. To update, pull the new container image."
					text: qsTrId("settings_firmware_container_update_available").arg(Global.firmwareUpdate.onlineAvailableVersion)
				}
			}

			ListItemComponent {
				preferredVisible: root._updateAvailable
					&& Services.settings.canAccess(VenusOS.User_AccessType_SuperUser)

				ListText {
					//% "Update build date/time"
					text: qsTrId("settings_firmware_update_build_date_time")
					dataItem.uid: Services.platform.serviceUid + "/Firmware/Online/AvailableBuild"
				}
			}
		}
	}
}