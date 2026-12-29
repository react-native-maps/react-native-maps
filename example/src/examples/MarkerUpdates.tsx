import React from 'react';
import {
  Dimensions,
  Image,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import MapView, {Marker} from 'react-native-maps';

const {width, height} = Dimensions.get('window');
const ASPECT_RATIO = width / height;
const LATITUDE = 37.78825;
const LONGITUDE = -122.4324;
const LATITUDE_DELTA = 0.0922;
const LONGITUDE_DELTA = LATITUDE_DELTA * ASPECT_RATIO;
const COLUMNS = 5;
const MARKER_COUNT = 30;
const REMOTE_IMAGE_URI = 'https://reactnative.dev/img/tiny_logo.png';

interface MarkerInfo {
  /** Changes when "Replace all" swaps every marker for a new one */
  key: string;
  index: number;
  coordinate: {latitude: number; longitude: number};
}

/**
 * Changes custom markers in the ways that used to make Google markers flash
 * or go stale. Use it with Google Maps on both platforms:
 *
 * - Tap a marker: only that one should change, and none should flash. The
 *   label at the top should name the marker under your finger.
 * - "Reverse order" and "Replace all": no marker should flash or disappear,
 *   and Android shouldn't show a red default pin.
 * - "Toggle badges": badges should appear and disappear right away.
 * - Marker 0 loads a remote image without an onLoad handler. The image should
 *   show up without touching anything.
 */
export default function MarkerUpdates({provider}: any) {
  const [selectedIndex, setSelectedIndex] = React.useState<number | null>(null);
  const [lastPressed, setLastPressed] = React.useState('nothing yet');
  const [isReversed, setIsReversed] = React.useState(false);
  const [hasBadges, setHasBadges] = React.useState(false);
  const [generation, setGeneration] = React.useState(0);

  const markers = makeMarkers(generation);
  const orderedMarkers = isReversed ? [...markers].reverse() : markers;

  return (
    <View style={StyleSheet.absoluteFill}>
      <MapView
        provider={provider}
        style={StyleSheet.absoluteFill}
        initialRegion={{
          latitude: LATITUDE,
          longitude: LONGITUDE,
          latitudeDelta: LATITUDE_DELTA,
          longitudeDelta: LONGITUDE_DELTA,
        }}
        onPress={event => {
          // On iOS, a marker press also reaches the map
          if (event.nativeEvent.action !== 'marker-press') {
            setSelectedIndex(null);
            setLastPressed('map');
          }
        }}>
        {orderedMarkers.map(({key, index, coordinate}) => {
          const isSelected = index === selectedIndex;
          return (
            <Marker
              key={key}
              coordinate={coordinate}
              anchor={{x: 0.5, y: 0.5}}
              zIndex={isSelected ? 1 : 0}
              onPress={() => {
                setSelectedIndex(index);
                setLastPressed(`marker ${index}`);
              }}>
              <View style={[styles.marker, isSelected && styles.selected]}>
                {index === 0 ? (
                  <Image
                    source={{uri: REMOTE_IMAGE_URI}}
                    style={styles.image}
                  />
                ) : (
                  <Text style={styles.markerText}>{index}</Text>
                )}
              </View>
              {hasBadges && <View style={styles.badge} />}
            </Marker>
          );
        })}
      </MapView>
      <View style={styles.controls}>
        <Text testID="lastPressed">Last pressed: {lastPressed}</Text>
        <View style={styles.buttons}>
          <Button
            title="Reverse order"
            onPress={() => setIsReversed(value => !value)}
          />
          <Button
            title="Replace all"
            onPress={() => setGeneration(value => value + 1)}
          />
          <Button
            title="Toggle badges"
            onPress={() => setHasBadges(value => !value)}
          />
        </View>
      </View>
    </View>
  );
}

function Button({title, onPress}: {title: string; onPress: () => void}) {
  return (
    <TouchableOpacity style={styles.button} onPress={onPress}>
      <Text>{title}</Text>
    </TouchableOpacity>
  );
}

function makeMarkers(generation: number): MarkerInfo[] {
  const rows = MARKER_COUNT / COLUMNS;
  return Array.from({length: MARKER_COUNT}, (_, index) => {
    const column = index % COLUMNS;
    const row = Math.floor(index / COLUMNS);
    return {
      key: `${generation}-${index}`,
      index,
      coordinate: {
        latitude: LATITUDE + (row / (rows - 1) - 0.5) * LATITUDE_DELTA * 0.5,
        longitude:
          LONGITUDE + (column / (COLUMNS - 1) - 0.5) * LONGITUDE_DELTA * 0.7,
      },
    };
  });
}

const styles = StyleSheet.create({
  marker: {
    width: 36,
    height: 36,
    borderRadius: 18,
    borderWidth: 2,
    borderColor: 'white',
    backgroundColor: '#3366cc',
    alignItems: 'center',
    justifyContent: 'center',
  },
  selected: {
    backgroundColor: '#cc3333',
  },
  markerText: {
    color: 'white',
  },
  image: {
    width: 24,
    height: 24,
  },
  badge: {
    position: 'absolute',
    top: 0,
    right: 0,
    width: 12,
    height: 12,
    borderRadius: 6,
    backgroundColor: 'orange',
  },
  controls: {
    position: 'absolute',
    bottom: 40,
    left: 12,
    right: 12,
    padding: 12,
    borderRadius: 12,
    backgroundColor: 'rgba(255,255,255,0.9)',
  },
  buttons: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    marginTop: 8,
  },
  button: {
    padding: 8,
    borderRadius: 8,
    backgroundColor: '#dddddd',
  },
});
